class_name IrohGameLink
extends GameLink
## Connection via the server ID (docs/multiplayer/REMOTE_ACCESS.md, "Addresses"): the same interface as
## [NetLink], the link comes from the Rust class `IrohLink` (QUIC, direct or through the
## relay, end-to-end encrypted). Guest: [method dial]; host: [method wrap].

## The connection is up (access granted, game stream open).
signal opened

## States of the Rust side.
enum Phase { RESOLVE, CONNECT, ACCESS, OPEN, CLOSED }

const MAX_PER_POLL := 64
const STATUS_EVERY_MS := 1000

## As in [NetLink]; on the host the short form of the guest's node ID.
var remote_ip: String = ""
var max_incoming: int = GameMessage.MAX_LENGTH * 4
## Full server ID once resolved (guest).
var server_id: String = ""
## The player's input (code, link or ID).
var input: String = ""
var direct: bool = false
var rtt_ms: int = 0
## Coordinator response: name, version, passwort, online …
var info: Dictionary = {}
## Access rejection: {grund, text}; empty as long as none came.
var denied: Dictionary = {}

var _native: Object
var _phase: int = Phase.RESOLVE
var _done: bool = false
var _status_ms: int = 0
var _reason: String = ""


## Connects to a code, link or ID; null without the library or for unusable input.
static func dial(text: String, password: String = "", relay_only: bool = false) -> IrohGameLink:
	if not FernAddress.available() or not FernAddress.is_fern(text):
		return null
	var target := FernStore.target(text)
	var token := FernStore.token(target)
	# Found on the home network: without a coordinator, the addresses come via mDNS.
	var coordinator := "aus" if LanScan.is_lan(target) else ""
	var native: Object = ClassDB.class_call_static(
		FernAddress.NATIVE, &"dial", target, coordinator, "", password, token, relay_only
	)
	var link := IrohGameLink.new()
	link._native = native
	link.input = text
	return link


## Host end of an accepted connection (from `IrohServer.take_links`).
static func wrap(native: Object) -> IrohGameLink:
	var link := IrohGameLink.new()
	link._native = native
	link._phase = Phase.OPEN
	link._refresh()
	return link


func is_open() -> bool:
	return _phase == Phase.OPEN and not _done


func is_closed() -> bool:
	return _done


## "direkt, 23 ms" or "über Relay, 80 ms".
func describe() -> String:
	return "%s, %d ms" % ["direkt" if direct else "über Relay", rtt_ms]


func send_request(msg: Dictionary) -> bool:
	var text := GameMessage.encode(msg)
	if text.is_empty():
		_drop("%s (%s)" % [str(msg.get("typ", "?")), GameMessage.problem(msg)])
		return false
	if _done:
		return false
	return _native.call(&"send_text", text)


func poll() -> void:
	if _done:
		return
	var phase: int = _native.call(&"state")
	if phase == Phase.OPEN and _phase != Phase.OPEN:
		_phase = phase
		_refresh()
		_remember()
		opened.emit()
	_phase = phase
	if Time.get_ticks_msec() - _status_ms > STATUS_EVERY_MS:
		_refresh()
	for text: String in _native.call(&"take_messages", MAX_PER_POLL):
		if text.to_utf8_buffer().size() > max_incoming:
			_drop("Nachricht zu lang")
			continue
		var msg := GameMessage.decode(text)
		if msg.is_empty():
			_drop("unlesbarer Text")
		else:
			message_received.emit(msg)
	if _phase == Phase.CLOSED:
		_finish()


func close(reason: String = "") -> void:
	if not _done:
		_native.call(&"close", reason)


func _refresh() -> void:
	_status_ms = Time.get_ticks_msec()
	var status: Variant = JSON.parse_string(_native.call(&"status_json"))
	if not status is Dictionary:
		return
	var s: Dictionary = status
	direct = bool(s.get("direkt", false))
	rtt_ms = int(s.get("rtt_ms", 0))
	server_id = str(s.get("server_id", ""))
	remote_ip = str(s.get("gegenstelle", ""))
	info = s.get("info", {}) if s.get("info") is Dictionary else {}
	var access: Variant = s.get("zugang")
	if access is Dictionary and (access as Dictionary).get("ok") == false:
		denied = {"grund": str(access.get("grund", "")), "text": str(access.get("text", ""))}
	_reason = str(s.get("grund", ""))


## Guest: remembers code → ID and the access token.
func _remember() -> void:
	if input.is_empty() or server_id.is_empty():
		return
	var access: Variant = JSON.parse_string(_native.call(&"status_json")).get("zugang")
	var token := str((access as Dictionary).get("token", "")) if access is Dictionary else ""
	FernStore.remember(input, server_id, str(info.get("name", "")), token)


func _finish() -> void:
	_done = true
	_refresh()
	if not denied.is_empty() and not input.is_empty():
		FernStore.note_denied(input, str(denied["grund"]), str(denied["text"]))
		if denied["grund"] == "passwort" and not server_id.is_empty():
			FernStore.forget_token(server_id)
	closed.emit(_reason if not _reason.is_empty() else NetLink.LOST)
