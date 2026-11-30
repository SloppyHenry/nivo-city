class_name GameClient
extends Node
## Der Client-Teil in der Spielwelt: besitzt das Client-Ende der Verbindung, hält das letzte
## Abbild ([ClientState]), schickt Anfragen und meldet Änderungen per Signal nach oben.

## Das Abbild hat sich geändert (auch beim `willkommen`).
signal state_changed(state: ClientState)
## Der Server hat eine Anfrage abgelehnt.
signal rejected(code: String, text: String)

var state := ClientState.new()

var _link: GameLink
var _movement := MovementThrottle.new()
var _next_id: int = 0
var _hello_frame: int = 0


## Verbindet das Client-Ende [param link] für den Spieler [param player_id].
func setup(link: GameLink, player_id: String = GameMessage.LOCAL_PLAYER) -> void:
	_link = link
	state.player_id = player_id
	_link.message_received.connect(_on_message)


## Meldet sich beim Server an.
func _ready() -> void:
	if _link == null:
		return
	_hello_frame = Engine.get_process_frames()
	_link.send_request(GameMessage.hello(_request_id(), state.player_id))


## Erst die Post, dann die nächste fällige Bewegungsmeldung.
func _process(delta: float) -> void:
	if _link == null:
		return
	_link.poll()
	if not state.welcomed:
		return
	var report := _movement.take(delta)
	if not report.is_empty():
		var msg := GameMessage.movement(
			_request_id(), state.player_id, report["pos"], report["yaw"], report["mode"]
		)
		_link.send_request(msg)


## Vermerkt die eigene Lage; gesendet wird höchstens zehnmal je Sekunde.
func report_movement(pos: Vector2, yaw: float, mode: int) -> void:
	_movement.offer(pos, yaw, mode)


func _request_id() -> int:
	_next_id += 1
	return _next_id


func _on_message(msg: Dictionary) -> void:
	if str(msg["typ"]) == GameMessage.FEHLER:
		var code := str(msg["code"])
		var text := str(msg["text"])
		print("GameClient: Server lehnt ab (%s): %s" % [code, text])
		rejected.emit(code, text)
		return
	if not state.apply(msg):
		return
	if str(msg["typ"]) == GameMessage.WILLKOMMEN:
		var frames := Engine.get_process_frames() - _hello_frame
		print('GameClient: willkommen für "%s" nach %d Frames' % [state.player_id, frames])
	state_changed.emit(state)
