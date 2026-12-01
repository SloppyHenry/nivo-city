class_name NetServer
extends RefCounted
## Netzzugang eines Servers: nimmt TCP-Verbindungen an, führt TLS- und
## WebSocket-Handschlag und meldet jede fertige Verbindung als [NetLink].

## Eine neue Verbindung steht; der Empfänger muss sie von nun an abfragen.
signal connected(link: NetLink)

## So lange darf ein Handschlag dauern.
const HANDSHAKE_MS := 5000
## So viele Handschläge laufen höchstens gleichzeitig.
const MAX_PENDING := 16

var _tcp := TCPServer.new()
var _tls: TLSOptions
## Laufende Handschläge: {tls: StreamPeerTLS|null, link: NetLink|null, since: int}.
var _pending: Array[Dictionary] = []


## Lauscht auf [param port] (0 = freier Port); mit [param tls] nur verschlüsselt.
func listen(port: int, tls: TLSOptions = null) -> Error:
	_tls = tls
	return _tcp.listen(port)


## Der tatsächlich belegte Port.
func port() -> int:
	return _tcp.get_local_port()


func is_listening() -> bool:
	return _tcp.is_listening()


func poll() -> void:
	if not _tcp.is_listening():
		return
	while _tcp.is_connection_available():
		_take(_tcp.take_connection())
	for entry: Dictionary in _pending.duplicate():
		_advance(entry)


func stop() -> void:
	_tcp.stop()
	for entry: Dictionary in _pending:
		if entry["link"] != null:
			(entry["link"] as NetLink).close()
	_pending.clear()


func _take(tcp: StreamPeerTCP) -> void:
	if tcp == null or _pending.size() >= MAX_PENDING:
		if tcp != null:
			tcp.disconnect_from_host()
		return
	var entry := {"tls": null, "link": null, "since": Time.get_ticks_msec()}
	if _tls == null:
		entry["link"] = NetLink.accept(tcp)
	else:
		var secure := StreamPeerTLS.new()
		if secure.accept_stream(tcp, _tls) != OK:
			return
		entry["tls"] = secure
	_pending.append(entry)


func _advance(entry: Dictionary) -> void:
	var link: NetLink = entry["link"]
	if link == null:
		var secure: StreamPeerTLS = entry["tls"]
		if secure != null:
			secure.poll()
			if secure.get_status() == StreamPeerTLS.STATUS_CONNECTED:
				entry["link"] = NetLink.accept(secure)
			elif secure.get_status() != StreamPeerTLS.STATUS_HANDSHAKING:
				_pending.erase(entry)
	else:
		var state := link.advance()
		if state == WebSocketPeer.STATE_OPEN:
			_pending.erase(entry)
			connected.emit(link)
			return
		if state == WebSocketPeer.STATE_CLOSED:
			_pending.erase(entry)
			return
	if Time.get_ticks_msec() - int(entry["since"]) > HANDSHAKE_MS:
		_pending.erase(entry)
