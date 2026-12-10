class_name ServerCore
extends RefCounted
## The server part of the game as pure logic: holds players, money and clock and decides.
## [method handle] answers requests, [method tick] drives time. Only [GameHost] calls it.

## Room for UUID account IDs (36 characters) from the admin service or coordinator.
const MAX_ID_LENGTH := 40
## Amount of the test booking (only if [member allow_test_booking]).
const TEST_AMOUNT := 10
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
## Maximum number of guests (the local player doesn't count).
const MAX_GUESTS := 16
const MAX_KNOWN := 1000  # players a world remembers at most (names are free)

var clock := GameClock.new()
## Unix seconds for shifts; tests set their own.
var wall_clock: Callable = LifeRules.unix_now
var allow_test_booking: bool = false  # test bookings by the local player (developer builds)
## May the local player use the bird view? In multiplayer only in developer builds. Guests never.
var local_may_fly: bool = true
## Spawn point of new players in multiplayer ([ServerSpawn]); {} in single player.
var spawn: Dictionary = {}
## Residential buildings with door points ([ServerHomes]); empty = everyone at [member spawn].
var homes: Array[Dictionary] = []
## Map of the session {art, id, name, pruefsumme}; sent to the guests with `willkommen`.
var map_info: Dictionary = {}
## The same map for download; null = not shared.
var map_share: MapShare
var max_guests: int = MAX_GUESTS
## The server's accounts; null = guests join by name only (tests, old worlds).
var accounts: AccountService
## true once something worth saving changed; [member urgent] saves without waiting (escrow).
var dirty: bool = false
var urgent: bool = false

var _players: Dictionary[String, PlayerRecord] = {}
## Server uptime in seconds, the measure for the movement check.
var _time: float = 0.0
var _minute: int = 0
var _broadcast := PositionBroadcast.new()
var _profiles := ProfileBroadcast.new()
var phones := PhonePresence.new()
var mobil: MobilNet = null  # stations and routes ([MobilDesk]); null without streets
var market: Dictionary = {}  # the order market, section `markt` of the world ([MarketDesk])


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


## Requests before login.
func _open(msg: Dictionary, player_id: String) -> Array[Dictionary]:
	match str(msg["typ"]):
		GameMessage.HALLO:
			return _hello(msg, player_id)
		GameMessage.AUSKUNFT:
			var reason: String = JoinRules.refusal(_players, player_id, player_id, max_guests).get(
				"text", ""
			)
			return [GameMessage.query_reply(msg, map_info, connected_ids().size(), reason)]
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


## Advances time; on every new game minute the state goes to all connected players,
## the other players' positions per [PositionBroadcast].
func tick(delta: float) -> Array[Dictionary]:
	_time += maxf(delta, 0.0)
	clock.advance(delta)
	var online := _online()
	# Figures first, then positions: this way the figure is in place when it first appears.
	var out: Array[Dictionary] = _profiles.take()
	out.append_array(_broadcast.tick(maxf(delta, 0.0), online))
	out.append_array(phones.tick(self, online))
	if clock.minute() == _minute:
		return out
	_minute = clock.minute()
	for player: PlayerRecord in online:
		out.append(GameMessage.state(player.id, state_of(player.id, false)))
		out.append_array(LifeDesk.settle(self, player))
	return out


## [param player_id] leaves the session; money and position are kept.
func leave(player_id: String) -> void:
	var player := record(player_id)
	if player == null or not player.connected:
		return
	player.connected = false
	player.has_position = false
	_broadcast.forget(player_id)
	_profiles.forget(player_id)
	dirty = true


## Sets the game clock from a validated `uhr` section.
func restore_clock(section: Dictionary) -> void:
	clock.restore(section)
	_minute = clock.minute()


## IDs of the connected players.
func connected_ids() -> Array[String]:
	var out: Array[String] = []
	for player: PlayerRecord in _players.values():
		if player.connected:
			out.append(player.id)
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
	return MobilDesk.with_route(out, player) if with_life else out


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


## New player: gets a primary apartment and starts at its door; without homes at [member spawn].
func _home_spot(player: PlayerRecord) -> Dictionary:
	if homes.is_empty():
		return spawn
	var taken: Array = []
	for other: PlayerRecord in _players.values():
		if other != player:
			var id := ServerHomes.home_id(other.leben)
			if not id.is_empty():
				taken.append(id)
	var near := Vector2(float(spawn.get("x", 0.0)), float(spawn.get("z", 0.0)))
	player.leben = LifeRules.assign_home(player.leben, homes, taken, near)
	var at := ServerHomes.spot_of(player.leben, homes, player.id)
	return spawn if at.is_empty() else at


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
		player.restore_spot(_home_spot(player))
	MovementCheck.join(player, _time)
	if msg.has("name") and PlayerName.is_valid(name) or player_id != GameMessage.LOCAL_PLAYER:
		player.name = name
	var wish := AvatarCheck.clean(msg.get("avatar"))
	if not wish.is_empty():
		player.avatar = wish
	dirty = true
	LifeDesk.settle(self, player)  # shifts that ended while away
	_profiles.joined(player, _online())
	_profiles.add(phones.joined(player_id))
	var state := state_of(player_id)
	if player.has_spot:
		state["lage"] = player.spot_dict()
	var out := GameMessage.welcome(int(msg["anfrage_id"]), player_id, state)
	if not map_info.is_empty():
		out["karte"] = map_info
	var replies: Array[Dictionary] = [out]
	replies.append_array(ProfileBroadcast.refusal(msg))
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
		_profiles.changed(player, _online())
	return [GameMessage.state(player.id, state_of(player.id))]


## All connected players.
func _online() -> Array[PlayerRecord]:
	var out: Array[PlayerRecord] = []
	for player: PlayerRecord in _players.values():
		if player.connected:
			out.append(player)
	return out


## true if [param player_id] may fly freely (bird view, any distance).
func may_fly(player_id: String) -> bool:
	return player_id == GameMessage.LOCAL_PLAYER and local_may_fly


## Accepts or rejects a position; accepted ones get no response.
func _move(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var pos := Vector2(float(msg["x"]), float(msg["z"]))
	var mode := int(msg["modus"])
	if not MovementRules.is_mode(mode):
		return [GameMessage.error(ERR_MESSAGE, "Unbekannter Modus", msg)]
	if mode == PlayerModeSwitch.Mode.VOGEL and not may_fly(player.id):
		return _reject(msg, player, "Der Vogel ist im Mehrspieler abgeschaltet")
	if absf(pos.x) >= SaveGame.LIMIT or absf(pos.y) >= SaveGame.LIMIT:
		return _reject(msg, player, "Außerhalb der Welt")
	# The first report counts too if the server knows the spot.
	var known := player.has_position or player.has_spot and not may_fly(player.id)
	if known and not MovementCheck.allow(player, pos, mode, _time):
		var way := player.position.distance_to(pos)
		return _reject(msg, player, "Sprung um %.1f m" % way)
	# The larger budget after joining only applies to the first report.
	if not player.has_position:
		player.budget = minf(player.budget, MovementRules.SLACK)
	player.move_to(pos, float(msg["yaw"]), mode, _time)
	player.place = ServerPlace.of_player(msg.get("ort"), player.id)
	dirty = true
	return MobilDesk.moved(self, player, _time)


## Rejection including the valid position so the client jumps back.
func _reject(msg: Dictionary, player: PlayerRecord, text: String) -> Array[Dictionary]:
	var out := GameMessage.error(ERR_MOVEMENT, text, msg)
	if player.has_spot:
		out["lage"] = player.spot_dict()
	return [out]
