class_name IrohGameLink
extends GameLink
## Verbindung über die Server-ID (docs/server/RELAY.md §2.1): dieselbe Schnittstelle wie
## [NetLink], die Leitung kommt aus der Rust-Klasse `IrohLink` (QUIC, direkt oder übers
## Relay, Ende-zu-Ende verschlüsselt). Gast: [method dial]; Host: [method wrap].

## Die Verbindung steht (Zugang gewährt, Spielstrom offen).
signal opened

## Zustände der Rust-Seite.
enum Phase { RESOLVE, CONNECT, ACCESS, OPEN, CLOSED }

const MAX_PER_POLL := 64
const STATUS_EVERY_MS := 1000

## Wie bei [NetLink]; am Host die Kurzform der Knoten-ID des Gasts.
var remote_ip: String = ""
var max_incoming: int = GameMessage.MAX_LENGTH * 4
## Volle Server-ID, sobald aufgelöst (Gast).
var server_id: String = ""
## Eingabe des Spielers (Code, Link oder ID).
var input: String = ""
var direct: bool = false
var rtt_ms: int = 0
## Antwort des Koordinators: name, version, passwort, online …
var info: Dictionary = {}
## Ablehnung des Zugangs: {grund, text}; leer, solange keine kam.
var denied: Dictionary = {}

var _native: Object
var _phase: int = Phase.RESOLVE
var _done: bool = false
var _status_ms: int = 0
var _reason: String = ""


## Baut zu Code, Link oder ID auf; null ohne Bibliothek oder bei unbrauchbarer Eingabe.
static func dial(text: String, password: String = "", relay_only: bool = false) -> IrohGameLink:
	if not FernAddress.available() or not FernAddress.is_fern(text):
		return null
	var target := FernStore.target(text)
	var token := FernStore.token(target)
	# Im Heimnetz gefunden: ohne Koordinator, die Adressen kommen über mDNS.
	var coordinator := "aus" if LanScan.is_lan(target) else ""
	var native: Object = ClassDB.class_call_static(
		FernAddress.NATIVE, &"dial", target, coordinator, "", password, token, relay_only
	)
	var link := IrohGameLink.new()
	link._native = native
	link.input = text
	return link


## Host-Ende einer angenommenen Verbindung (aus `IrohServer.take_links`).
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


## „direkt, 23 ms“ bzw. „über Relay, 80 ms“.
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


## Gast: Code → ID und Zugangstoken merken.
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
