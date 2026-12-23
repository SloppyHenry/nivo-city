class_name MapLive
extends Node
## Live connection for the map server (`native/map_mcp`): lets an AI client read and change
## the map that is open in the editor. Off until switched on in the "Karte" menu, and off
## again after quitting. Listens on 127.0.0.1 only, on a free port. Port and a random token
## go into [constant FILE], readable by this user only; without the token nothing is answered.
## One request per connection: a line of JSON in, a line of JSON out ([MapLiveDesk]).

const FILE := "user://map_live.json"
const HOST := "127.0.0.1"
const MAX_CLIENTS := 4
## A connection without a full request is closed after this time in s.
const PATIENCE := 20.0

## Switched on for this run of the game (survives loading another map).
static var wanted := false

var desk: MapLiveDesk
var show: MapLiveShow
var file := FILE

var _server := TCPServer.new()
var _token := ""
## Open connections: {"peer", "data" (PackedByteArray), "age"}.
var _clients: Array[Dictionary] = []


## The running connection of editor [param m]; null while it is off.
static func of(m: BuildMode) -> MapLive:
	return m.get_node_or_null(^"MapLive") as MapLive


## Switches the connection of editor [param m] on or off; status text.
static func toggle(m: BuildMode) -> String:
	var live := of(m)
	wanted = live == null
	if live != null:
		live.stop()
		live.name = "MapLiveAus"
		live.queue_free()
		return "KI-Verbindung aus."
	if attach(m):
		return "KI-Verbindung an: Eine KI auf diesem Rechner darf diese Karte jetzt ändern."
	wanted = false
	return "KI-Verbindung nicht möglich."


## Starts the connection for editor [param m] if it is [member wanted].
static func attach(m: BuildMode) -> bool:
	if not wanted:
		return false
	var live := MapLive.new()
	live.name = "MapLive"
	live.desk = MapLiveDesk.new()
	live.desk.setup(m)
	if not live.start():
		live.free()
		return false
	m.add_child(live)
	live.show = MapLiveShow.new()
	live.show.setup(m)
	live.add_child(live.show)
	live.desk.applied.connect(live.show.play)
	return true


## State for the switch: `off`, `waiting`, `connected`, `paused` or `stopped`.
static func state(m: BuildMode) -> StringName:
	var live := of(m)
	if live == null:
		return &"off"
	var why := live.desk.log.gate()
	if not why.is_empty():
		return StringName(why)
	return &"connected" if live.desk.log.connected(Time.get_ticks_msec()) else &"waiting"


func start() -> bool:
	if _server.listen(0, HOST) != OK:
		return false
	_token = Crypto.new().generate_random_bytes(24).hex_encode()
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f == null:
		_server.stop()
		return false
	# Before the token is written; systems without these rights keep user:// private anyway.
	FileAccess.set_unix_permissions(file, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	f.store_string(JSON.stringify({"port": _server.get_local_port(), "token": _token}))
	f.close()
	return true


func stop() -> void:
	if not _server.is_listening():
		return
	_server.stop()
	for c: Dictionary in _clients:
		(c["peer"] as StreamPeerTCP).disconnect_from_host()
	_clients.clear()
	# Another editor may have replaced the file meanwhile.
	if FileAccess.get_file_as_string(file).contains(_token):
		DirAccess.remove_absolute(file)


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	while _server.is_connection_available():
		var peer := _server.take_connection()
		if _clients.size() >= MAX_CLIENTS:
			peer.disconnect_from_host()
		else:
			_clients.append({"peer": peer, "data": PackedByteArray(), "age": 0.0})
	for c: Dictionary in _clients.duplicate():
		c["age"] += delta
		if not _serve(c) or float(c["age"]) > PATIENCE:
			(c["peer"] as StreamPeerTCP).disconnect_from_host()
			_clients.erase(c)


## Reads what has arrived and answers a full request; false when the connection is done.
func _serve(c: Dictionary) -> bool:
	var peer: StreamPeerTCP = c["peer"]
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return false
	var n := peer.get_available_bytes()
	if n <= 0:
		return true
	var got: Array = peer.get_data(n)
	if got[0] != OK:
		return false
	var data: PackedByteArray = c["data"]
	data.append_array(got[1])
	c["data"] = data
	if data.size() > MapData.MAX_BYTES:
		return false
	if data[data.size() - 1] != 10:
		return data[0] == 123  # only JSON objects may go on
	var answer := answer_to(data.get_string_from_utf8())
	if not answer.is_empty():
		peer.put_data((JSON.stringify(answer, "", false) + "\n").to_utf8_buffer())
	return false


## Answer to request line [param line]; empty (silence) without the right token.
func answer_to(line: String) -> Dictionary:
	var rq: Variant = JSON.parse_string(line)
	if not rq is Dictionary or _token.is_empty() or str(rq.get("token", "")) != _token:
		return {}
	return desk.handle(rq as Dictionary)
