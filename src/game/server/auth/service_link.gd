class_name ServiceLink
extends RefCounted
## The game server's link to the admin service (WebSocket, local only). Shows the shared
## secret after connecting and reconnects every [constant RETRY_SECONDS] after a loss.

signal message(msg: Dictionary)
signal connected
signal lost

const RETRY_SECONDS := 3.0
const MAX_BYTES := 1024 * 1024

var url: String = ""
var _secret: String = ""
var _ws: WebSocketPeer
var _open: bool = false
var _wait: float = 0.0


func _init(p_url: String, secret: String) -> void:
	url = p_url
	_secret = secret


func is_open() -> bool:
	return _open


## Sends; false if the link is currently down.
func send(msg: Dictionary) -> bool:
	if not _open:
		return false
	return _ws.send_text(JSON.stringify(msg)) == OK


func poll(delta: float) -> void:
	if _ws == null:
		_wait -= delta
		if _wait <= 0.0:
			_dial()
		return
	_ws.poll()
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN and not _open:
		_open = true
		_ws.send_text(JSON.stringify({"typ": "hallo", "geheimnis": _secret}))
		connected.emit()
	while _open and _ws.get_available_packet_count() > 0:
		var data: Variant = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
		if data is Dictionary:
			message.emit(data)
	if state == WebSocketPeer.STATE_CLOSED:
		_drop()


func close() -> void:
	if _ws != null:
		_ws.close()
		_ws.poll()
	_ws = null
	_open = false


func _dial() -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = MAX_BYTES
	# A mailbox for an app is larger than the default of 64 KiB.
	_ws.outbound_buffer_size = MAX_BYTES
	if _ws.connect_to_url(url) != OK:
		_drop()


func _drop() -> void:
	var was_open := _open
	_ws = null
	_open = false
	_wait = RETRY_SECONDS
	if was_open:
		lost.emit()
