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

var clock := GameClock.new()
## Testbuchungen annehmen (Entwickler-Builds).
var allow_test_booking: bool = false

var _players: Dictionary[String, PlayerRecord] = {}
## Laufzeit des Servers in Sekunden, Maß für die Bewegungsprüfung.
var _time: float = 0.0
var _minute: int = 0


## Bearbeitet eine Anfrage; liefert die Nachrichten an den Client.
func handle(msg: Dictionary) -> Array[Dictionary]:
	var problem := GameMessage.problem(msg)
	if not problem.is_empty():
		return [GameMessage.error(ERR_MESSAGE, problem)]
	var player_id := str(msg["spieler_id"]) if msg.has("spieler_id") else ""
	if player_id.is_empty() or player_id.length() > MAX_ID_LENGTH:
		return [GameMessage.error(ERR_MESSAGE, "Spieler-ID unbrauchbar")]
	if msg["typ"] == GameMessage.HALLO:
		return _hello(msg, player_id)
	var player := record(player_id)
	if player == null or not player.connected:
		return [GameMessage.error(ERR_UNKNOWN_PLAYER, "Erst „hallo“ schicken", msg)]
	return _dispatch(msg, player)


## Anfragen eines angemeldeten Spielers.
func _dispatch(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	match str(msg["typ"]):
		GameMessage.BEWEGUNG:
			return _move(msg, player)
		GameMessage.TESTBUCHUNG:
			return _test_booking(msg, player)
		_:
			return [GameMessage.error(ERR_MESSAGE, "Keine Anfrage: %s" % msg["typ"], msg)]


## Zeit weiterzählen; bei jeder neuen Spielminute geht der Zustand an alle Verbundenen.
func tick(delta: float) -> Array[Dictionary]:
	_time += maxf(delta, 0.0)
	clock.advance(delta)
	var out: Array[Dictionary] = []
	if clock.minute() == _minute:
		return out
	_minute = clock.minute()
	for player: PlayerRecord in _players.values():
		if player.connected:
			out.append(GameMessage.state(player.id, state_of(player.id)))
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
	var player := _ensure(player_id)
	player.restore(sections)
	clock.restore(sections["uhr"])
	_minute = clock.minute()
	if not player.connected:
		return []
	return [GameMessage.state(player_id, state_of(player_id))]


func _ensure(player_id: String) -> PlayerRecord:
	if not _players.has(player_id):
		var player := PlayerRecord.new(player_id)
		player.wallet = Wallet.opening(clock.seconds)
		_players[player_id] = player
	return _players[player_id]


func _hello(msg: Dictionary, player_id: String) -> Array[Dictionary]:
	_ensure(player_id).connected = true
	return [GameMessage.welcome(int(msg["anfrage_id"]), player_id, state_of(player_id))]


## Anerkennt eine Lage oder lehnt den Sprung ab; Anerkanntes bleibt ohne Antwort.
func _move(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var pos := Vector2(float(msg["x"]), float(msg["z"]))
	var mode := int(msg["modus"])
	if not MovementRules.is_mode(mode):
		return [GameMessage.error(ERR_MESSAGE, "Unbekannter Modus", msg)]
	if absf(pos.x) >= SaveGame.LIMIT or absf(pos.y) >= SaveGame.LIMIT:
		return [GameMessage.error(ERR_MOVEMENT, "Außerhalb der Welt", msg)]
	if player.has_position:
		var way := player.position.distance_to(pos)
		var limit := MovementRules.reach(player.mode, mode, _time - player.seen_at)
		if way > limit:
			var text := "Sprung um %.1f m (möglich: %.1f m)" % [way, limit]
			return [GameMessage.error(ERR_MOVEMENT, text, msg)]
	player.move_to(pos, float(msg["yaw"]), mode, _time)
	return []


func _test_booking(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if not allow_test_booking:
		return [GameMessage.error(ERR_FORBIDDEN, "Testbuchungen sind abgeschaltet", msg)]
	if not player.wallet.book(TEST_AMOUNT, Wallet.REASON_TEST, clock.seconds):
		return [GameMessage.error(ERR_FORBIDDEN, "Buchung nicht möglich", msg)]
	var out := GameMessage.money_changed(
		player.id, player.wallet.to_dict(), TEST_AMOUNT, Wallet.REASON_TEST
	)
	out["anfrage_id"] = int(msg["anfrage_id"])
	return [out]
