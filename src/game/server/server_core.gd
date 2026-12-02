class_name ServerCore
extends RefCounted
## Der Server-Teil des Spiels als reine Logik: hält Spieler, Geld und Uhr und entscheidet.
## [method handle] nimmt eine Anfrage an und liefert die Antworten, [method tick] treibt die
## Zeit. Nur [GameHost] ruft diese Klasse auf; der Client schickt Nachrichten.

const MAX_ID_LENGTH := 32
## Betrag der Testbuchung (nur wenn [member allow_test_booking]).
const TEST_AMOUNT := 10
const ERR_MESSAGE := "ungueltig"
const ERR_UNKNOWN_PLAYER := "unbekannt"
const ERR_FORBIDDEN := "verboten"
const ERR_MOVEMENT := "bewegung_unplausibel"
const ERR_NAME := "name"
const ERR_NAME_TAKEN := "name_belegt"
const ERR_FULL := "voll"
const ERR_RATE := "zu_viele"
const ERR_TOKEN := "token"
## Höchstzahl der Gäste (der lokale Spieler zählt nicht).
const MAX_GUESTS := 16
## So viele Spieler merkt sich eine Welt höchstens (Namen sind frei wählbar).
const MAX_KNOWN := 1000

var clock := GameClock.new()
## Testbuchungen des lokalen Spielers annehmen (Entwickler-Builds).
var allow_test_booking: bool = false
## Darf der lokale Spieler in den Vogel? Im Mehrspieler nur in Entwickler-Builds. Gäste nie.
var local_may_fly: bool = true
## Stelle neuer Spieler im Mehrspieler ([ServerSpawn]); {} im Einzelspieler.
var spawn: Dictionary = {}
## Karte der Runde {art, id, name, pruefsumme}; geht mit `willkommen` an die Gäste.
var map_info: Dictionary = {}
## Dieselbe Karte zum Herunterladen; null = keine Weitergabe.
var map_share: MapShare
var max_guests: int = MAX_GUESTS
## true, sobald sich Speicherwürdiges geändert hat ([WorldStore] setzt es zurück).
var dirty: bool = false

var _players: Dictionary[String, PlayerRecord] = {}
## Laufzeit des Servers in Sekunden, Maß für die Bewegungsprüfung.
var _time: float = 0.0
var _minute: int = 0
var _broadcast := PositionBroadcast.new()


## Anfragen, die eine Verbindung vor der Anmeldung stellen darf.
static func is_open_request(type: String) -> bool:
	return type in [GameMessage.HALLO, GameMessage.AUSKUNFT, GameMessage.KARTE_HOLEN]


## Bearbeitet eine Anfrage; liefert die Nachrichten an den Client.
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


## Anfragen vor der Anmeldung.
func _open(msg: Dictionary, player_id: String) -> Array[Dictionary]:
	match str(msg["typ"]):
		GameMessage.HALLO:
			return _hello(msg, player_id)
		GameMessage.AUSKUNFT:
			var reason: String = _refusal(player_id, player_id).get("text", "")
			return [GameMessage.query_reply(msg, map_info, connected_ids().size(), reason)]
		_:
			return _map_part(msg)


func _map_part(msg: Dictionary) -> Array[Dictionary]:
	var part := {} if map_share == null else map_share.reply(msg)
	if part.is_empty():
		return [GameMessage.error(ERR_MESSAGE, "Dieses Kartenstück gibt es nicht", msg)]
	return [part]


## Anfragen eines angemeldeten Spielers.
func _dispatch(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	match str(msg["typ"]):
		GameMessage.BEWEGUNG:
			return _move(msg, player)
		GameMessage.TESTBUCHUNG:
			return _test_booking(msg, player)
		GameMessage.PING:
			return [GameMessage.pong(msg)]
		_:
			return [GameMessage.error(ERR_MESSAGE, "Keine Anfrage: %s" % msg["typ"], msg)]


## Zeit weiterzählen; bei jeder neuen Spielminute geht der Zustand an alle Verbundenen,
## die Lage der Mitspieler nach [PositionBroadcast].
func tick(delta: float) -> Array[Dictionary]:
	_time += maxf(delta, 0.0)
	clock.advance(delta)
	var online: Array[PlayerRecord] = []
	for player: PlayerRecord in _players.values():
		if player.connected:
			online.append(player)
	var out: Array[Dictionary] = _broadcast.tick(maxf(delta, 0.0), online)
	if clock.minute() == _minute:
		return out
	_minute = clock.minute()
	for player: PlayerRecord in online:
		out.append(GameMessage.state(player.id, state_of(player.id)))
	return out


## [param player_id] verlässt die Runde; Geld und Lage bleiben erhalten.
func leave(player_id: String) -> void:
	var player := record(player_id)
	if player == null or not player.connected:
		return
	player.connected = false
	player.has_position = false
	_broadcast.forget(player_id)
	dirty = true


## Spieluhr aus einem geprüften Abschnitt `uhr` stellen.
func restore_clock(section: Dictionary) -> void:
	clock.restore(section)
	_minute = clock.minute()


## IDs der verbundenen Spieler.
func connected_ids() -> Array[String]:
	var out: Array[String] = []
	for player: PlayerRecord in _players.values():
		if player.connected:
			out.append(player.id)
	return out


## Alle bekannten Spieler, auch abwesende.
func records() -> Array[PlayerRecord]:
	var out: Array[PlayerRecord] = []
	out.assign(_players.values())
	return out


## Der Spieler [param player_id]; null, wenn es ihn nicht gibt.
func record(player_id: String) -> PlayerRecord:
	return _players.get(player_id)


## Abschnitte `profil`, `geld`, `uhr` für Client und Spielstand.
func state_of(player_id: String) -> Dictionary:
	var player := record(player_id)
	if player == null:
		return ServerSections.defaults(clock.seconds)
	var out := player.to_dict()
	out["uhr"] = clock.to_dict()
	return out


## Übernimmt den Server-Teil eines Spielstands (ungeprüft erlaubt) für [param player_id].
func restore(player_id: String, data: Dictionary) -> Array[Dictionary]:
	var sections := ServerSections.sanitize(data)
	var player := ensure(player_id)
	player.restore(sections)
	restore_clock(sections["uhr"])
	if not player.connected:
		return []
	return [GameMessage.state(player_id, state_of(player_id))]


## Der Spieler [param player_id]; neu mit Startgeld, wenn es ihn noch nicht gibt.
func ensure(player_id: String) -> PlayerRecord:
	if not _players.has(player_id):
		var player := PlayerRecord.new(player_id)
		player.wallet = Wallet.opening(clock.seconds)
		_players[player_id] = player
	return _players[player_id]


func _hello(msg: Dictionary, player_id: String) -> Array[Dictionary]:
	var name := str(msg.get("name", player_id)).strip_edges()
	if not _may_use(player_id, str(msg.get("token", ""))):
		var text := "Der Name „%s“ ist auf diesem Server vergeben (Token fehlt oder falsch)" % name
		return [GameMessage.error(ERR_TOKEN, text, msg)]
	var refusal := _refusal(player_id, name)
	if not refusal.is_empty():
		return [GameMessage.error(str(refusal["code"]), str(refusal["text"]), msg)]
	var player := ensure(player_id)
	player.connected = true
	if not player.has_spot:
		player.restore_spot(spawn)
	MovementCheck.join(player, _time)
	if msg.has("name") and PlayerName.is_valid(name) or player_id != GameMessage.LOCAL_PLAYER:
		player.name = name
	dirty = true
	var state := state_of(player_id)
	if player.has_spot:
		state["lage"] = player.spot_dict()
	var out := GameMessage.welcome(int(msg["anfrage_id"]), player_id, state)
	if not map_info.is_empty():
		out["karte"] = map_info
	if player_id != GameMessage.LOCAL_PLAYER and player.token_hash.is_empty():
		var token := PlayerToken.create()
		player.token_hash = PlayerToken.digest(token)
		out["token"] = token
	return [out]


## false, wenn der Name schon ein Token hat und [param token] nicht dazu passt.
func _may_use(player_id: String, token: String) -> bool:
	var player := record(player_id)
	if player_id == GameMessage.LOCAL_PLAYER or player == null:
		return true
	return player.token_hash.is_empty() or PlayerToken.matches(token, player.token_hash)


## Warum [param player_id] nicht beitreten darf: {code, text}, sonst {}.
## Der lokale Spieler darf immer.
func _refusal(player_id: String, name: String) -> Dictionary:
	if player_id == GameMessage.LOCAL_PLAYER:
		return {}
	var problem := PlayerName.problem(name)
	if problem.is_empty() and PlayerName.id_of(name) != player_id:
		problem = "Name und Spieler-ID passen nicht zusammen"
	if not problem.is_empty():
		return {"code": ERR_NAME, "text": problem}
	var taken := connected_ids().any(func(id: String) -> bool: return _answers_to(id, player_id))
	if taken:
		return {"code": ERR_NAME_TAKEN, "text": "Der Name „%s“ ist schon in der Runde" % name}
	var guests := connected_ids().filter(
		func(id: String) -> bool: return id != GameMessage.LOCAL_PLAYER
	)
	var known_full := not _players.has(player_id) and _players.size() >= MAX_KNOWN
	if guests.size() >= max_guests or known_full:
		return {"code": ERR_FULL, "text": "Der Server ist voll"}
	return {}


## true, wenn der Verbundene [param id] die ID oder den Namen [param wanted] trägt.
func _answers_to(id: String, wanted: String) -> bool:
	return id == wanted or PlayerName.id_of(_players[id].name) == wanted


## true, wenn [param player_id] frei fliegen darf (Vogel, beliebige Strecken).
func may_fly(player_id: String) -> bool:
	return player_id == GameMessage.LOCAL_PLAYER and local_may_fly


## Anerkennt eine Lage oder lehnt sie ab; Anerkanntes bleibt ohne Antwort.
func _move(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var pos := Vector2(float(msg["x"]), float(msg["z"]))
	var mode := int(msg["modus"])
	if not MovementRules.is_mode(mode):
		return [GameMessage.error(ERR_MESSAGE, "Unbekannter Modus", msg)]
	if mode == PlayerModeSwitch.Mode.VOGEL and not may_fly(player.id):
		return _reject(msg, player, "Der Vogel ist im Mehrspieler abgeschaltet")
	if absf(pos.x) >= SaveGame.LIMIT or absf(pos.y) >= SaveGame.LIMIT:
		return _reject(msg, player, "Außerhalb der Welt")
	# Auch die erste Meldung zählt, wenn der Server die Stelle kennt.
	var known := player.has_position or player.has_spot and not may_fly(player.id)
	if known and not MovementCheck.allow(player, pos, mode, _time):
		var way := player.position.distance_to(pos)
		return _reject(msg, player, "Sprung um %.1f m" % way)
	# Der größere Vorrat nach dem Beitritt gilt nur für die erste Meldung.
	if not player.has_position:
		player.budget = minf(player.budget, MovementRules.SLACK)
	player.move_to(pos, float(msg["yaw"]), mode, _time)
	dirty = true
	return []


## Ablehnung samt der gültigen Lage, damit der Client zurückspringt.
func _reject(msg: Dictionary, player: PlayerRecord, text: String) -> Array[Dictionary]:
	var out := GameMessage.error(ERR_MOVEMENT, text, msg)
	if player.has_spot:
		out["lage"] = player.spot_dict()
	return [out]


func _test_booking(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if not allow_test_booking or player.id != GameMessage.LOCAL_PLAYER:
		return [GameMessage.error(ERR_FORBIDDEN, "Testbuchungen sind abgeschaltet", msg)]
	if not player.wallet.book(TEST_AMOUNT, Wallet.REASON_TEST, clock.seconds):
		return [GameMessage.error(ERR_FORBIDDEN, "Buchung nicht möglich", msg)]
	dirty = true
	var out := GameMessage.money_changed(
		player.id, player.wallet.to_dict(), TEST_AMOUNT, Wallet.REASON_TEST
	)
	out["anfrage_id"] = int(msg["anfrage_id"])
	return [out]
