class_name ServerHub
extends RefCounted
## Connects the links to the [ServerCore]: binds every connection to its player ID,
## enforces rate, length and timeout and delivers responses and broadcasts.
## Pure logic without a node; the owner calls [method tick] once per frame.

signal player_joined(player_id: String)
signal player_left(player_id: String, reason: String)
## Every message for a player, also if no connection of theirs is here ([CompanionDesk]).
signal sent(msg: Dictionary)

## A guest must have sent `hallo` by then.
const HELLO_SECONDS := 5.0
## How long a guest may stay silent.
const IDLE_SECONDS := 10.0
## A server frame hitch counts at most this much.
const MAX_STEP := 1.0
## Longest guest request in bytes.
const MAX_REQUEST_BYTES := 4096
## Connections without login tolerated beyond the player count.
const SPARE_PEERS := 8
## How long a closed connection may still send.
const CLOSE_SECONDS := 2.0
## Pause after a failed account request, disconnect after this many failures.
const LOGIN_PAUSE := 1.0
const MAX_LOGIN_FAILS := 10

const TIMEOUT_TEXT := "Zeitüberschreitung"
const FULL_TEXT := "Der Server ist voll"
const SLOW_TEXT := "Anmeldung dauert zu lange"
const ABUSE_TEXT := "Zu viele Nachrichten"
const LOGIN_WAIT_TEXT := "Bitte kurz warten und erneut versuchen"
const LOGIN_ABUSE_TEXT := "Zu viele Fehlversuche"

var core: ServerCore
var chat := ChatRelay.new()
var music_clock := MusicClock.new()
var login: ServerLogin
## Join check at the admin service; null = none (listen server, tests).
var gate: JoinGate
## Join password ("" = none) and extra info for the info response ([ChatMessage.OPTIONAL]).
var join_password: String = ""
var info_extra: Dictionary = {}
## Counted messages (in and out) and bytes of closed links.
var message_count: int = 0
var _bytes_gone: int = 0

var _peers: Array[ServerPeer] = []
## Closed connections still draining: [link, remaining time].
var _closing: Array[Array] = []


func _init(p_core: ServerCore) -> void:
	core = p_core
	login = ServerLogin.new(core, _login_failed, _peers.has)


## The player in the same process; always [constant GameMessage.LOCAL_PLAYER].
func add_local(link: GameLink) -> void:
	_add(ServerPeer.new(link, true))


## A connection from outside.
func add_guest(link: GameLink) -> void:
	if _peers.size() >= core.max_guests + SPARE_PEERS:
		_retire(link, FULL_TEXT)
		return
	if link is NetLink:
		(link as NetLink).max_incoming = MAX_REQUEST_BYTES
	_add(ServerPeer.new(link))


## IDs of the logged-in players.
func players() -> Array[String]:
	var out: Array[String] = []
	for peer: ServerPeer in _peers:
		if not peer.player_id.is_empty():
			out.append(peer.player_id)
	return out


## Advances time, delivers mail, checks limits.
func tick(delta: float) -> void:
	deliver(core.tick(delta))
	deliver(music_clock.tick(core, delta))
	deliver(CinemaDesk.tick(core, delta))
	var step := clampf(delta, 0.0, MAX_STEP)
	for peer: ServerPeer in _peers.duplicate():
		peer.age += step
		peer.idle += step
		peer.guard.refill(step)
		peer.login_wait = maxf(peer.login_wait - step, 0.0)
		peer.link.poll()
		if _peers.has(peer):
			_check(peer)
	_drain(step)


## Distributes broadcasts to the logged-in receivers (`spieler_id`).
func deliver(messages: Array[Dictionary]) -> void:
	if messages.is_empty():
		return
	var by_id: Dictionary[String, Array] = {}
	for peer: ServerPeer in _peers:
		(by_id.get_or_add(peer.player_id, []) as Array).append(peer)
	for msg: Dictionary in messages:
		sent.emit(msg)
		for peer: ServerPeer in by_id.get(str(msg.get("spieler_id", "")), []):
			peer.link.send_request(msg)
			message_count += 1


## Disconnects all guests (server shutting down).
func close_guests(reason: String) -> void:
	for peer: ServerPeer in _peers.duplicate():
		if not peer.local:
			_remove(peer, reason)


## true while closed connections are still sending.
func is_draining() -> bool:
	return not _closing.is_empty()


## Only drives draining connections (during shutdown).
func drain(delta: float) -> void:
	_drain(delta)


func _add(peer: ServerPeer) -> void:
	_peers.append(peer)
	peer.link.message_received.connect(_on_message.bind(peer))
	peer.link.closed.connect(_on_closed.bind(peer))


func _on_message(msg: Dictionary, peer: ServerPeer) -> void:
	if not _peers.has(peer):
		return
	peer.idle = 0.0
	message_count += 1
	if not peer.local and not _admit(msg, peer):
		return
	if msg["typ"] == ChatMessage.CHAT_SENDEN:
		var id := peer.player_id
		deliver(chat.take(msg, id, core.record(id).name, core.connected_ids()))
		return
	var hello: bool = peer.player_id.is_empty() and msg["typ"] == GameMessage.HALLO
	if hello and not peer.local and not _hello_allowed(msg, peer):
		return
	_handle(msg, peer)


## A guest's `hallo`: checks the password, asks the service (then waits).
func _hello_allowed(msg: Dictionary, peer: ServerPeer) -> bool:
	if not join_password.is_empty() and str(msg.get("server_passwort", "")) != join_password:
		_refuse(msg, peer, "Falsches Beitrittspasswort")
		return false
	if gate == null or gate.passed(msg):
		return true
	gate.check(msg, _after_gate.bind(msg, peer))
	return false


func _after_gate(ok: bool, reason: String, msg: Dictionary, peer: ServerPeer) -> void:
	if not _peers.has(peer):
		return
	if ok:
		_handle(msg, peer)
	else:
		_refuse(msg, peer, reason)


func _refuse(msg: Dictionary, peer: ServerPeer, reason: String) -> void:
	peer.link.send_request(GameMessage.error(ServerCore.ERR_TOKEN, reason, msg))
	_remove(peer, reason)


## Disconnects player [param player_id] (admin service); false if not connected.
func kick(player_id: String, reason: String) -> bool:
	for peer: ServerPeer in _peers:
		if peer.player_id == player_id and not peer.local:
			peer.link.send_request(GameMessage.error(ServerCore.ERR_FORBIDDEN, reason))
			_remove(peer, reason)
			return true
	return false


func bytes_total() -> int:
	var sum := _bytes_gone
	for peer: ServerPeer in _peers:
		sum += _bytes_of(peer.link)
	return sum


static func _bytes_of(link: GameLink) -> int:
	var net := link as NetLink
	return 0 if net == null else net.bytes_sent + net.bytes_received


func _handle(msg: Dictionary, peer: ServerPeer) -> void:
	if AccountMessage.is_request(str(msg["typ"])) and not peer.local:
		login.request(msg, peer)
		return
	var replies := core.handle(msg)
	if peer.player_id.is_empty() and msg["typ"] == GameMessage.HALLO:
		_bind(str(msg["spieler_id"]), replies, peer)
		return
	deliver(replies.filter(func(r: Dictionary) -> bool: return not peer.gets(r)))
	for reply: Dictionary in replies.filter(peer.gets):
		if reply["typ"] == GameMessage.KARTE_STUECK:
			peer.count_map_part(core.map_share.parts())
		elif reply["typ"] == GameMessage.AUSKUNFT_ANTWORT:
			reply.merge(info_extra)
		peer.link.send_request(reply)
		sent.emit(reply)


## Failed attempt of a connection: pause, disconnect after [constant MAX_LOGIN_FAILS].
func _login_failed(peer: ServerPeer) -> void:
	peer.login_fails += 1
	peer.login_wait = LOGIN_PAUSE
	if peer.login_fails >= MAX_LOGIN_FAILS:
		_remove(peer, LOGIN_ABUSE_TEXT)


## Response to a `hallo`: bind or disconnect with a reason.
func _bind(player_id: String, replies: Array[Dictionary], peer: ServerPeer) -> void:
	for reply: Dictionary in replies:
		peer.link.send_request(reply)
		sent.emit(reply)
	if replies.is_empty() or replies[0]["typ"] != GameMessage.WILLKOMMEN:
		if not peer.local:
			_remove(peer, str(replies[0].get("text", "")) if not replies.is_empty() else "")
		return
	peer.player_id = player_id
	player_joined.emit(player_id)


## Checks a guest's rate and binding.
func _admit(msg: Dictionary, peer: ServerPeer) -> bool:
	if not peer.guard.take():
		if peer.guard.strikes == 1:
			peer.link.send_request(GameMessage.error(ServerCore.ERR_RATE, ABUSE_TEXT, msg))
		return false
	var claimed := str(msg.get("spieler_id", ""))
	var problem := ""
	if claimed == GameMessage.LOCAL_PLAYER:
		problem = "Diese Spieler-ID ist vergeben"
	elif not peer.player_id.is_empty() and claimed != peer.player_id:
		problem = "Fremde Spieler-ID"
	elif peer.player_id.is_empty() and not ServerCore.is_open_request(str(msg["typ"])):
		problem = "Erst „hallo“ schicken"
	if problem.is_empty():
		return true
	peer.link.send_request(GameMessage.error(ServerCore.ERR_FORBIDDEN, problem, msg))
	return false


func _check(peer: ServerPeer) -> void:
	if peer.local:
		return
	# Unreadable messages count like rate violations.
	peer.guard.strikes += peer.link.dropped - peer.counted_drops
	peer.counted_drops = peer.link.dropped
	if peer.guard.is_abusive():
		_remove(peer, ABUSE_TEXT)
	elif peer.player_id.is_empty() and peer.age > HELLO_SECONDS:
		_remove(peer, SLOW_TEXT)
	elif peer.idle > IDLE_SECONDS:
		_remove(peer, TIMEOUT_TEXT)


func _on_closed(reason: String, peer: ServerPeer) -> void:
	if _peers.has(peer):
		_remove(peer, reason)


func _remove(peer: ServerPeer, reason: String) -> void:
	_peers.erase(peer)
	_bytes_gone += _bytes_of(peer.link)
	if not peer.link.is_closed():
		_retire(peer.link, reason)
	if not peer.player_id.is_empty():
		core.leave(peer.player_id)
		deliver(HomeUseDesk.stand_up(core, peer.player_id))
		player_left.emit(peer.player_id, reason)


func _retire(link: GameLink, reason: String) -> void:
	link.close(reason)
	_closing.append([link, CLOSE_SECONDS])


func _drain(delta: float) -> void:
	for entry: Array in _closing.duplicate():
		var link: GameLink = entry[0]
		entry[1] = float(entry[1]) - delta
		link.poll()
		if link.is_closed() or float(entry[1]) <= 0.0:
			_closing.erase(entry)
