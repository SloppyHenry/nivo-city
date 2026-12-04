class_name NetLink
extends GameLink
## Verbindung übers Netz: ein [WebSocketPeer], je Textpaket eine Nachricht, dieselben
## JSON-Texte wie beim [LocalLink]. Zugestellt wird nur während [method poll]. Was vor dem
## Verbindungsaufbau gesendet wird, wartet. Der Gast baut mit [method connect_to] auf, der
## Server nimmt mit [method accept] an ([NetServer]).

## Die Verbindung steht.
signal opened

## So lange darf der Aufbau dauern.
const CONNECT_TIMEOUT_MS := 8000
## So viele Nachrichten warten höchstens auf den Aufbau.
const MAX_WAITING := 32
## So viele Pakete werden je Aufruf von [method poll] zugestellt.
const MAX_PER_POLL := 64
const BUFFER_BYTES := 256 * 1024
## Ein Schlussgrund im WebSocket-Rahmen fasst höchstens 123 Bytes.
const MAX_REASON_BYTES := 123
const LOST := "Verbindung verloren"
const NO_ANSWER := "Keine Antwort vom Server"

## Längste angenommene Nachricht in Bytes; der Server setzt sie niedriger.
var max_incoming: int = GameMessage.MAX_LENGTH * 4
## Gezählte Nutzdaten (ohne WebSocket- und TCP-Rahmen).
## IP der Gegenstelle (nur am Server-Ende, sonst ""); über den Fernzugang die vom
## Verwaltungsdienst durchgereichte ([FernOrigin]).
var remote_ip: String = ""
var bytes_sent: int = 0
var bytes_received: int = 0

var _ws := WebSocketPeer.new()
var _waiting: Array[String] = []
var _open: bool = false
## Wir haben das Ende veranlasst: nichts mehr zustellen.
var _closing: bool = false
var _done: bool = false
var _reason: String = ""
var _started_ms: int = Time.get_ticks_msec()
## Server-Ende: nach dem Aufbau die durchgereichte Herkunft prüfen.
var _accepted: bool = false


func _init() -> void:
	_ws.inbound_buffer_size = BUFFER_BYTES
	_ws.outbound_buffer_size = BUFFER_BYTES


## Baut zu einer eingetippten Adresse auf ([ServerAddress]); null, wenn sie nicht taugt.
static func dial(text: String, default_port: int) -> NetLink:
	var to := ServerAddress.parse(text, default_port)
	if to == null:
		return null
	var options: TLSOptions = NetTls.client_options(to) if to.tls else null
	var link := NetLink.new()
	return link if link._ws.connect_to_url(to.url(), options) == OK else null


## Baut zu [param address]:[param port] auf; mit [param tls] verschlüsselt. null, wenn schon
## die Adresse unbrauchbar ist.
static func connect_to(address: String, port: int, tls: TLSOptions = null) -> NetLink:
	var link := NetLink.new()
	var host := "[%s]" % address if address.contains(":") else address
	var url := "%s://%s:%d" % ["ws" if tls == null else "wss", host, port]
	if link._ws.connect_to_url(url, tls) != OK:
		return null
	return link


## Server-Ende über eine angenommene TCP- oder TLS-Verbindung; null bei Fehlern.
static func accept(stream: StreamPeer) -> NetLink:
	var link := NetLink.new()
	var tcp := stream as StreamPeerTCP
	if stream is StreamPeerTLS:
		tcp = (stream as StreamPeerTLS).get_stream() as StreamPeerTCP
	if tcp != null:
		link.remote_ip = tcp.get_connected_host()
	link._accepted = true
	return link if link._ws.accept_stream(stream) == OK else null


func is_open() -> bool:
	return _open and not _closing and not _done


func is_closed() -> bool:
	return _done


func send_request(msg: Dictionary) -> bool:
	var text := GameMessage.encode(msg)
	if text.is_empty():
		_drop("%s (%s)" % [str(msg.get("typ", "?")), GameMessage.problem(msg)])
		return false
	if _closing or _done:
		return false
	if _open:
		return _send_text(text)
	if _waiting.size() >= MAX_WAITING:
		_drop("zu viele wartende Nachrichten")
		return false
	_waiting.append(text)
	return true


func poll() -> void:
	if _done:
		return
	var state := advance()
	if _open and not _closing:
		_receive()
	if state == WebSocketPeer.STATE_CLOSED:
		_finish()


## Treibt nur den Verbindungsaufbau und das Senden, stellt nichts zu.
func advance() -> WebSocketPeer.State:
	_ws.poll()
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN and not _open:
		_open = true
		if _accepted:
			_take_origin()
		for text: String in _waiting:
			_send_text(text)
		_waiting.clear()
		opened.emit()
	elif state == WebSocketPeer.STATE_CONNECTING:
		if Time.get_ticks_msec() - _started_ms > CONNECT_TIMEOUT_MS:
			_reason = NO_ANSWER
			_ws.close(-1)
	return state


## Schluss: danach meldet [signal GameLink.closed] auf beiden Seiten. Der Besitzer ruft bis
## [method is_closed] weiter [method poll]. Was die Gegenseite wissen muss, gehört in
## [param reason]: Nachrichten kurz davor können dort verloren gehen.
func close(reason: String = "") -> void:
	if _closing or _done:
		return
	_closing = true
	_reason = reason
	var text := reason
	while text.to_utf8_buffer().size() > MAX_REASON_BYTES:
		text = text.left(text.length() - 1)
	_ws.close(1000, text)
	_ws.poll()


func _take_origin() -> void:
	var now := int(Time.get_unix_time_from_system())
	var ip := FernOrigin.read(_ws.get_requested_url(), FernOrigin.secret, now)
	if not ip.is_empty():
		remote_ip = ip


func _send_text(text: String) -> bool:
	if _ws.send_text(text) != OK:
		_drop("Sendepuffer voll")
		return false
	bytes_sent += text.to_utf8_buffer().size()
	return true


func _receive() -> void:
	var count := 0
	while count < MAX_PER_POLL and not _closing and _ws.get_available_packet_count() > 0:
		count += 1
		var packet := _ws.get_packet()
		if not _ws.was_string_packet():
			close("Binärdaten sind nicht erlaubt")
			return
		bytes_received += packet.size()
		if packet.size() > max_incoming:
			_drop("Nachricht zu lang (%d Bytes)" % packet.size())
			continue
		var msg := GameMessage.decode(packet.get_string_from_utf8())
		if msg.is_empty():
			_drop("unlesbarer Text")
		else:
			message_received.emit(msg)


func _finish() -> void:
	_done = true
	if _reason.is_empty():
		_reason = _ws.get_close_reason()
	if _reason.is_empty():
		_reason = LOST if _open else NO_ANSWER
	closed.emit(_reason)
