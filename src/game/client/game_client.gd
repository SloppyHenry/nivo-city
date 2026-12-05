class_name GameClient
extends Node
## Der Client-Teil in der Spielwelt: besitzt das Client-Ende der Verbindung, hält das letzte
## Abbild ([ClientState]), schickt Anfragen und meldet Änderungen per Signal nach oben.
## Über das Netz ([NetLink]) schickt er zusätzlich `ping` und meldet das Ende der Verbindung.

## Das Abbild hat sich geändert (auch beim `willkommen`).
signal state_changed(state: ClientState)
## Der Server hat eine Anfrage abgelehnt.
signal rejected(code: String, text: String)
## Der Server hat die Anmeldung angenommen; [member ClientState.spot] ist gesetzt.
signal welcomed(state: ClientState)
## Lage der Mitspieler (siehe [RemotePlayers]).
signal players_changed(list: Array)
## Antwortzeit eines `ping` in ms.
signal ping_measured(ms: float)
## Name und Figur eines Mitspielers.
signal profile_received(player_id: String, name: String, avatar: Dictionary)
## Der Server hat eine Bewegung abgelehnt; hierhin gehört die Figur ({x, z, yaw, modus}).
signal corrected(spot: Dictionary)
## Chatzeile vom Server; [param from_name] leer = Meldung des Servers.
signal chat_received(id: int, from_name: String, text: String)
## Die Verwaltung hat Chatzeile [param id] gelöscht.
signal chat_removed(id: int)
## Die Netzverbindung ist zu Ende; einmalig.
signal disconnected(reason: String)
## Verkehrsstand vom Server ([TrafficCodec], Base64).
signal traffic_received(data: String)

## Entwickler-Taste (nur in Debug-Builds): Testbuchung über +10 CR.
const TEST_BOOKING_KEY := KEY_F7
const PING_SECONDS := 2.0
## So lange darf der Server schweigen.
const SILENCE_SECONDS := 10.0
const TIMEOUT_TEXT := "Der Server antwortet nicht mehr"

var state := ClientState.new()
## Die Server-Uhr (Ampeln im Mehrspieler).
var server_time := ServerTime.new()
## Sitzung des Kontos auf diesem Server ([SessionStore]).
var token: String = ""
## false: Der Server lässt diesen Spieler nicht in den Vogel, also nicht melden.
var may_fly: bool = true
## true: noch keine Bewegungen melden (die Figur steht noch nicht richtig).
var holding: bool = false
## Prüfsumme der eigenen Karte; "" = nicht prüfen (derselbe Prozess).
var map_checksum: String = ""
## Figur, die beim `hallo` gewünscht wird; {} = die der Server kennt.
var avatar_wish: Dictionary = {}
## Eigener Ort drinnen ([ServerPlace]), geht mit jeder Bewegung mit; {} draußen.
var place: Dictionary = {}

var _link: GameLink
var _name: String = ""
var _remote: bool = false
var _movement := MovementThrottle.new()
var _next_id: int = 0
var _hello_frame: int = 0
var _silence: float = 0.0
var _until_ping: float = PING_SECONDS
## Offene Pings: anfrage_id -> Sendezeit in µs.
var _pings: Dictionary[int, int] = {}
var _lost: bool = false
## Letzte Fehlermeldung des Servers, falls er ohne Grund schließt.
var _last_error: String = ""


## Verbindet das Client-Ende [param link] für den Spieler [param player_id] mit dem
## Anzeigenamen [param player_name]. Vor dem Eintritt in den Baum oder per [method join].
func setup(
	link: GameLink, player_id: String = GameMessage.LOCAL_PLAYER, player_name: String = ""
) -> void:
	_link = link
	_name = player_name
	_remote = link is NetLink
	state.player_id = player_id
	_link.message_received.connect(_on_message)
	_link.closed.connect(_on_closed)


## Meldet sich beim Server an.
func _ready() -> void:
	join()


## Schickt `hallo`, sobald eine Leitung da ist.
func join() -> void:
	if _link == null:
		return
	_hello_frame = Engine.get_process_frames()
	var id := _request_id()
	_link.send_request(GameMessage.hello(id, state.player_id, _name, token, avatar_wish))


## Erst die Post, dann Lebenszeichen und die nächste fällige Bewegungsmeldung.
func _process(delta: float) -> void:
	if _link == null or _lost:
		return
	_link.poll()
	if _lost:
		return
	server_time.advance(delta)
	if _remote:
		_keep_alive(delta)
	if _lost or not state.welcomed:
		return
	var report := _movement.take(delta)
	if not report.is_empty():
		var msg := GameMessage.movement(
			_request_id(), state.player_id, report["pos"], report["yaw"], report["mode"]
		)
		if not place.is_empty():
			msg["ort"] = place
		_link.send_request(msg)


## Vermerkt die eigene Lage; gesendet wird höchstens zehnmal je Sekunde.
## Schickt eine Chatzeile an den Server.
func send_chat(text: String) -> void:
	if _link != null and state.welcomed:
		_link.send_request(ChatMessage.send(_request_id(), state.player_id, text))


func report_movement(pos: Vector2, yaw: float, mode: int) -> void:
	if holding or mode == PlayerModeSwitch.Mode.VOGEL and not may_fly:
		return
	_movement.offer(pos, yaw, mode)


## Bittet den Server um eine Testbuchung; er lehnt außerhalb von Debug-Builds ab.
func request_test_booking() -> void:
	if state.welcomed and not _lost:
		_link.send_request(GameMessage.test_booking(_request_id(), state.player_id))


## Bittet den Server um eine neue Figur; sie gilt erst mit seiner Antwort.
func request_avatar(avatar: Dictionary) -> void:
	if state.welcomed and not _lost:
		_link.send_request(GameMessage.avatar_change(_request_id(), state.player_id, avatar))


## Verbindung selbst beenden (ohne [signal disconnected]).
func leave() -> void:
	if _link == null or _lost:
		return
	_lost = true
	_link.close("Verlassen")
	_link.poll()


## Beim Verlassen der Welt verabschiedet sich ein Gast.
func _exit_tree() -> void:
	if _remote:
		leave()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not OS.is_debug_build() or key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == TEST_BOOKING_KEY:
		get_viewport().set_input_as_handled()
		request_test_booking()


func _keep_alive(delta: float) -> void:
	var step := minf(delta, 1.0)
	_silence += step
	_until_ping -= step
	if _silence > SILENCE_SECONDS:
		_end(TIMEOUT_TEXT)
	elif _until_ping <= 0.0 and state.welcomed:
		_until_ping = PING_SECONDS
		var id := _request_id()
		_pings[id] = Time.get_ticks_usec()
		_link.send_request(GameMessage.ping(id, state.player_id))


func _request_id() -> int:
	_next_id += 1
	return _next_id


func _on_message(msg: Dictionary) -> void:
	_silence = 0.0
	match str(msg["typ"]):
		GameMessage.FEHLER:
			_last_error = str(msg["text"])
			print("GameClient: Server lehnt ab (%s): %s" % [msg["code"], _last_error])
			rejected.emit(str(msg["code"]), _last_error)
			var spot := ServerSections.spot(msg.get("lage"))
			if not spot.is_empty():
				_movement.clear()
				corrected.emit(spot)
		GameMessage.PONG:
			var sent: int = _pings.get(int(msg["anfrage_id"]), 0)
			if _pings.erase(int(msg["anfrage_id"])):
				ping_measured.emit((Time.get_ticks_usec() - sent) / 1000.0)
		GameMessage.MITSPIELER:
			if str(msg["spieler_id"]) == state.player_id:
				players_changed.emit(msg["liste"])
		GameMessage.VERKEHR:
			if str(msg["spieler_id"]) == state.player_id:
				traffic_received.emit(str(msg["daten"]))
		ChatMessage.CHAT:
			chat_received.emit(int(msg["id"]), str(msg["name"]), str(msg["text"]))
		ChatMessage.CHAT_WEG:
			chat_removed.emit(int(msg["id"]))
		GameMessage.PROFIL:
			if str(msg["spieler_id"]) == state.player_id:
				profile_received.emit(str(msg["id"]), str(msg["name"]), msg["avatar"])
		_:
			_apply(msg)


func _apply(msg: Dictionary) -> void:
	var welcome := str(msg["typ"]) == GameMessage.WILLKOMMEN
	if welcome and not map_checksum.is_empty():
		var map: Dictionary = msg.get("karte", {})
		if str(map.get("pruefsumme", "")) != map_checksum:
			_end(MapMatch.mismatch_text(map))
			return
	if not state.apply(msg):
		return
	if welcome or str(msg["typ"]) == GameMessage.ZUSTAND:
		server_time.sync(state.clock_seconds)
	if welcome:
		var frames := Engine.get_process_frames() - _hello_frame
		print('GameClient: willkommen für "%s" nach %d Frames' % [state.player_id, frames])
		welcomed.emit(state)
	state_changed.emit(state)


func _on_closed(reason: String) -> void:
	var generic := reason == NetLink.LOST and not _last_error.is_empty()
	_end(_last_error if generic else reason)


## Verbindung ist verloren oder unbrauchbar.
func _end(reason: String) -> void:
	if _lost:
		return
	leave()
	_lost = true
	disconnected.emit(reason)
