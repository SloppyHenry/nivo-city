class_name FakeMusicServer
extends RefCounted
## Tiny HTTP server for the music download tests (localhost only). Call [method poll] every
## frame. Paths: `/ok.mp3` answers, `/flaky.mp3` fails once (503) then answers, `/stall.mp3`
## sends half the file and hangs on its first request, `/dead.mp3` always answers 503.

const BODY_SIZE := 200_000

var port := 0
## Requests seen per path.
var hits: Dictionary = {}

var _server := TCPServer.new()
var _clients: Array[Dictionary] = []


func start(first_port: int) -> bool:
	for p in range(first_port, first_port + 50):
		if _server.listen(p, "127.0.0.1") == OK:
			port = p
			return true
	return false


func url(path: String) -> String:
	return "http://127.0.0.1:%d%s" % [port, path]


func stop() -> void:
	for c: Dictionary in _clients:
		(c["peer"] as StreamPeerTCP).disconnect_from_host()
	_server.stop()


func poll() -> void:
	while _server.is_connection_available():
		_clients.append({"peer": _server.take_connection(), "head": "", "sent": 0, "path": ""})
	for c: Dictionary in _clients.duplicate():
		_serve(c)


func _serve(c: Dictionary) -> void:
	var peer: StreamPeerTCP = c["peer"]
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_clients.erase(c)
		return
	if c["path"] == "":
		var n := peer.get_available_bytes()
		if n > 0:
			c["head"] = str(c["head"]) + peer.get_utf8_string(n)
		if not str(c["head"]).contains("\r\n\r\n"):
			return
		c["path"] = str(c["head"]).split(" ")[1]
		hits[c["path"]] = int(hits.get(c["path"], 0)) + 1
		c["mode"] = _mode(str(c["path"]), int(hits[c["path"]]))
		if c["mode"] == "fail":
			peer.put_data(
				(
					"HTTP/1.1 503 Busy\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
					. to_utf8_buffer()
				)
			)
			peer.disconnect_from_host()
			_clients.erase(c)
			return
		var head := "HTTP/1.1 200 OK\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % BODY_SIZE
		peer.put_data(head.to_utf8_buffer())
	var limit := BODY_SIZE / 2 if c["mode"] == "stall" else BODY_SIZE
	var chunk := mini(20_000, limit - int(c["sent"]))
	if chunk > 0:
		peer.put_data(PackedByteArray(range(chunk).map(func(_i: int) -> int: return 0)))
		c["sent"] = int(c["sent"]) + chunk
	elif c["mode"] != "stall":
		peer.disconnect_from_host()
		_clients.erase(c)


func _mode(path: String, nth: int) -> String:
	match path:
		"/flaky.mp3":
			return "fail" if nth == 1 else "ok"
		"/stall.mp3":
			return "stall" if nth == 1 else "ok"
		"/dead.mp3":
			return "fail"
	return "ok"
