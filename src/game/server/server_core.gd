class_name ServerCore
extends RefCounted
## The server part of the game as pure logic: [method handle] answers, [method tick] drives time.

## Room for UUID account IDs (36 characters) from the admin service or coordinator.
const MAX_ID_LENGTH := 40
const TEST_AMOUNT := 10  # test booking (only if allow_test_booking)
const ERR_MESSAGE := "ungueltig"
const ERR_UNKNOWN_PLAYER := "unbekannt"
const ERR_FORBIDDEN := "verboten"
const ERR_MOVEMENT := "bewegung_unplausibel"
const ERR_NAME := "name"
const ERR_NAME_TAKEN := "name_belegt"
const ERR_FULL := "voll"
const ERR_RATE := "zu_viele"
const ERR_AVATAR := "avatar"
const ERR_TOKEN := "token"
const MAX_GUESTS := 16  # the local player doesn't count
const MAX_KNOWN := 1000  # players a world remembers at most (names are free)

var clock := GameClock.new()
## Unix seconds for shifts; tests set their own.
var wall_clock: Callable = LifeRules.unix_now
var allow_test_booking: bool = false  # test bookings by the local player (developer builds)
## May the local player jump (loading, editor)? In multiplayer only in debug builds, guests never.
var local_free_jumps: bool = true
## Spawn point of new players in multiplayer ([ServerSpawn]); {} in single player.
var spawn: Dictionary = {}
var homes: Array[Dictionary] = []  # apartments with doors ([ServerHomes]); empty: [member spawn]
var flat_market: FlatMarket = null  # every apartment of the city ([FlatDesk])
## Map of the session {art, id, name, pruefsumme}; sent to the guests with `willkommen`.
var map_info: Dictionary = {}
var map_share: MapShare  # the same map for download; null = not shared
var max_guests: int = MAX_GUESTS
## The server's accounts; null = guests join by name only (tests, old worlds).
var accounts: AccountService
## true once something worth saving changed; [member urgent] saves without waiting (escrow).
var dirty: bool = false
var urgent: bool = false
var _players: Dictionary[String, PlayerRecord] = {}
var _time: float = 0.0  # server uptime in s, the measure for the movement check
var _minute: int = 0
var _broadcast := PositionBroadcast.new()
var profiles := ProfileBroadcast.new()
var phones := PhonePresence.new()
var city: CityLife = null  # the traffic guests take cars from ([TakenTraffic]); null = none
var walls: FootprintGrid = null  # footprints of the city's buildings; null = unknown
var mobil: MobilNet = null  # stations and routes ([MobilDesk]); null without streets
var boats := BoatDesk.new()
var taxi := TaxiTariff.new()  # set by the admin ([ServerSettingsFile], [TaxiDesk])
var market: Dictionary = {}  # order market, section `markt` ([MarketDesk])
var homes_state: Dictionary = {}  # furnished apartments, section `wohnungen` ([HomeDesk])


## Requests a connection may make before logging in.
static func is_open_request(type: String) -> bool:
	var open := [GameMessage.HALLO, GameMessage.AUSKUNFT, GameMessage.KARTE_HOLEN]
	return type in open or AccountMessage.is_request(type)


## Handles a request; returns the messages for the client.
func handle(msg: Dictionary) -> Array[Dictionary]:
	var problem := GameMessage.problem(msg)
	if not problem.is_empty():
		return [GameMessage.error(ERR_MESSAGE, problem)]
	var player_id := str(msg["spieler_id"]) if msg.has("spieler_id") else ""
	if player_id.is_empty() or player_id.length() > MAX_ID_LENGTH:
		return [GameMessage.error(ERR_MESSAGE, "Spieler-ID unbrauchbar")]
	if is_open_request(str(msg["typ"])):
		return _open(msg, player_id)
	var player := record(player_id)
	if player == null or not player.connected:
		return [GameMessage.error(ERR_UNKNOWN_PLAYER, "Erst „hallo“ schicken", msg)]
	return _dispatch(msg, player)


func _open(msg: Dictionary, player_id: String) -> Array[Dictionary]:
	match str(msg["typ"]):
		GameMessage.HALLO:
			return _hello(msg, player_id)
		GameMessage.AUSKUNFT:
			var reason: String = JoinRules.refusal(_players, player_id, player_id, max_guests).get(
				"text", ""
			)
			var map := MapFeatures.for_guests(map_info)
			return [GameMessage.query_reply(msg, map, connected_ids().size(), reason)]
		GameMessage.KARTE_HOLEN:
			return _map_part(msg)
		_:
			return AccountDesk.answer(accounts, _players, msg)


func _map_part(msg: Dictionary) -> Array[Dictionary]:
	var part := {} if map_share == null else map_share.reply(msg)
	var missing := GameMessage.error(ERR_MESSAGE, "Dieses Kartenstück gibt es nicht", msg)
	return [missing if part.is_empty() else part]


## Requests of a logged-in player.
func _dispatch(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	match str(msg["typ"]):
		GameMessage.BEWEGUNG:
			return _move(msg, player)
		GameMessage.TESTBUCHUNG:
			return LifeDesk.test_booking(self, msg, player)
		GameMessage.AVATAR_AENDERN:
			return _change_avatar(msg, player)
		GameMessage.PING:
			return [GameMessage.pong(msg)]
		_:
			return LifeDesk.answer(self, msg, player)


## Advances time; on every new game minute the state goes to all connected players.
func tick(delta: float) -> Array[Dictionary]:
	_time += maxf(delta, 0.0)
	clock.advance(delta)
	var present := online()
	# Figures first, then positions: this way the figure is in place when it first appears.
	var out: Array[Dictionary] = profiles.take()
	out.append_array(_broadcast.tick(maxf(delta, 0.0), present))
	out.append_array(phones.tick(self, present))
	out.append_array(boats.tick(maxf(delta, 0.0), present))
	if clock.minute() == _minute:
		return out
	_minute = clock.minute()
	for player: PlayerRecord in present:
		out.append(GameMessage.state(player.id, state_of(player.id, false)))
		out.append_array(LifeDesk.settle(self, player))
	return out


## [param player_id] leaves the session; money and position are kept.
func leave(player_id: String) -> void:
	var player := record(player_id)
	if player == null or not player.connected:
		return
	player.sign_off()
	boats.leave(player)
	_broadcast.forget(player_id)
	profiles.forget(player_id)
	profiles.changed(player, online())  # their standing cars go
	dirty = true


## Sets the game clock from a validated `uhr` section.
func restore_clock(section: Dictionary) -> void:
	clock.restore(section)
	_minute = clock.minute()


## IDs of the connected players.
func connected_ids() -> Array[String]:
	var out: Array[String] = []
	out.assign(online().map(func(p: PlayerRecord) -> String: return p.id))
	return out


## All known players, including absent ones.
func records() -> Array[PlayerRecord]:
	var out: Array[PlayerRecord] = []
	out.assign(_players.values())
	return out


## Player [param player_id]; null if they don't exist.
func record(player_id: String) -> PlayerRecord:
	return _players.get(player_id)


## Sections `profil`, `geld`, `uhr` and, unless [param with_life] is false, `leben`, `handy`, `navi`.
func state_of(player_id: String, with_life: bool = true) -> Dictionary:
	var player := record(player_id)
	if player == null:
		return ServerSections.defaults(clock.seconds)
	var out := player.to_dict()
	out.erase("leben")
	if not with_life:
		out.erase("handy")
	if with_life and not player.leben.is_empty():
		out["leben"] = LifeDesk.view(self, player)
	out["uhr"] = clock.to_dict()
	var flags := {TakenCar.NUMBERS: int(city != null), BoatMessage.FLAG: int(boats.count() > 0)}
	out.merge({SwimRules.FLAG: 1, JumpRules.FLAG: 1, TakenCar.FLAG: 1}.merged(flags))
	return MusicDesk.with_view(out, self, player) if with_life else out


## Takes over the server part of a save game (allowed unchecked) for [param player_id].
func restore(player_id: String, data: Dictionary) -> Array[Dictionary]:
	var sections := ServerSections.sanitize(data)
	var player := ensure(player_id)
	player.restore(sections)
	restore_clock(sections["uhr"])
	if not player.connected:
		return []
	return [GameMessage.state(player_id, state_of(player_id))]


## Player [param player_id]; new with starting money if they don't exist yet.
func ensure(player_id: String) -> PlayerRecord:
	if not _players.has(player_id):
		var player := PlayerRecord.new(player_id)
		if player_id != GameMessage.LOCAL_PLAYER:
			player.avatar = AvatarProfile.fallback(player_id)
		player.wallet = Wallet.opening(clock.seconds)
		player.leben = LifeRules.sanitize({}, wall_clock.call())
		player.handy = LifeRules.sanitize_phone({})
		_players[player_id] = player
	return _players[player_id]


func _hello(msg: Dictionary, player_id: String) -> Array[Dictionary]:
	var name := str(msg.get("name", player_id)).strip_edges()
	if not JoinRules.signed_in(accounts, player_id, str(msg.get("token", ""))):
		return [GameMessage.error(ERR_TOKEN, "Bitte neu anmelden", msg)]
	if accounts != null and player_id != GameMessage.LOCAL_PLAYER:
		name = accounts.nick_of(player_id)
	var refusal := JoinRules.refusal(_players, player_id, name, max_guests)
	if not refusal.is_empty():
		return [GameMessage.error(str(refusal["code"]), str(refusal["text"]), msg)]
	var player := ensure(player_id)
	player.connected = true
	if not player.has_spot:
		player.restore_spot(ServerHomes.start_spot(_players.values(), player, homes, spawn))
	MovementCheck.join(player, _time)
	if msg.has("name") and PlayerName.is_valid(name) or player_id != GameMessage.LOCAL_PLAYER:
		player.name = name
	var wish := AvatarCheck.clean(msg.get("avatar"))
	if not wish.is_empty():
		player.avatar = wish
	dirty = true
	LifeDesk.settle(self, player)  # shifts that ended while away
	profiles.joined(player, online())
	profiles.add(phones.joined(player_id))
	var state := state_of(player_id)
	if player.has_spot:
		state["lage"] = player.spot_dict()
	var out := GameMessage.welcome(int(msg["anfrage_id"]), player_id, state)
	if not map_info.is_empty():
		out["karte"] = MapFeatures.for_guests(map_info)
	var replies: Array[Dictionary] = [out]
	replies.append_array(ProfileBroadcast.refusal(msg) + HomeMove.notices(player))
	return replies


## Validates a new figure, takes it over and shows it to everyone.
func _change_avatar(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var refused := ProfileBroadcast.refusal(msg)
	if not refused.is_empty():
		return refused
	var wish := AvatarCheck.clean(msg["avatar"])
	if wish != player.avatar:
		player.avatar = wish
		dirty = true
		profiles.changed(player, online())
	return [GameMessage.state(player.id, state_of(player.id))]


## All connected players.
func online() -> Array[PlayerRecord]:
	var out: Array[PlayerRecord] = []
	for player: PlayerRecord in _players.values():
		if player.connected:
			out.append(player)
	return out


## true if [param player_id] may jump any distance.
func free_jumps(player_id: String) -> bool:
	return player_id == GameMessage.LOCAL_PLAYER and local_free_jumps


## Accepts or rejects a position; accepted ones get no response.
func _move(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var pos := Vector2(float(msg["x"]), float(msg["z"]))
	var mode := int(msg["modus"])
	if not MovementRules.is_mode(mode):
		return [GameMessage.error(ERR_MESSAGE, "Unbekannter Modus", msg)]
	var no := DoorDesk.refusal(self, player, msg)
	no += boats.refusal(player, msg, pos, mode, clock.seconds)
	if not no.is_empty():
		return _reject(msg, player, no)
	var known := MovementRules.checked(player, msg, free_jumps(player.id))
	var swim := SwimRules.posture_of(msg)
	if known and not MovementCheck.allow(player, pos, mode, _time, swim, msg.get("ort")):
		return _reject(msg, player, "Sprung um %.1f m" % player.position.distance_to(pos))
	if not player.has_position:  # the larger join budget only holds for the first report
		player.budget = minf(player.budget, MovementRules.SLACK)
	SwimRules.move(player, msg, pos, mode, _time, city)
	player.place = ServerPlace.of_player(msg.get("ort"), player.id)
	dirty = true
	return MobilDesk.moved(self, player, _time)


## Rejection including the valid position so the client jumps back.
func _reject(msg: Dictionary, player: PlayerRecord, text: String) -> Array[Dictionary]:
	var out := GameMessage.error(ERR_MOVEMENT, text, msg)
	if player.has_spot:
		out["lage"] = player.spot_dict()
	return [out]
