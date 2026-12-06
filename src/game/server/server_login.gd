class_name ServerLogin
extends RefCounted
## Guests' account requests (register, log in, log out) at the [ServerHub]: brake per
## connection and per IP; the account service hashes passwords in the background.

## Failed attempts per IP: from [constant LoginBrake.FREE] on the wait grows.
const IP_WAIT_TEXT := "Zu viele Fehlversuche von dieser Adresse. Bitte später erneut."

var core: ServerCore
## Brake per IP address (key = IP).
var ip_brake := LoginBrake.new()
## Time source in Unix seconds; tests set their own.
var now: Callable = func() -> float: return Time.get_unix_time_from_system()
## Called with the connection on every failed attempt (pause, disconnect).
var _failed: Callable
## true while the connection is still at the hub (responses may arrive later).
var _connected: Callable


func _init(p_core: ServerCore, failed: Callable, connected: Callable) -> void:
	core = p_core
	_failed = failed
	_connected = connected


## IP of the connection; "" for links without a network (tests, local).
static func ip_of(peer: ServerPeer) -> String:
	if peer.link is IrohGameLink:
		return "iroh:" + (peer.link as IrohGameLink).remote_ip
	var net := peer.link as NetLink
	return "" if net == null else net.remote_ip


func request(msg: Dictionary, peer: ServerPeer) -> void:
	if peer.login_wait > 0.0:
		peer.link.send_request(
			GameMessage.error(ServerCore.ERR_RATE, ServerHub.LOGIN_WAIT_TEXT, msg)
		)
		return
	var ip := ip_of(peer)
	if not ip.is_empty() and ip_brake.wait(ip, now.call()) > 0.0:
		peer.link.send_request(GameMessage.error(ServerCore.ERR_RATE, IP_WAIT_TEXT, msg))
		return
	var problem := GameMessage.problem(msg)
	if not problem.is_empty() or str(msg.get("spieler_id", "")).is_empty():
		_done([GameMessage.error(ServerCore.ERR_MESSAGE, problem)], peer, ip)
		return
	AccountDesk.answer_async(core.accounts, core._players, msg, _done.bind(peer, ip))


func _done(replies: Array[Dictionary], peer: ServerPeer, ip: String) -> void:
	if not _connected.call(peer):
		return
	for reply: Dictionary in replies:
		peer.link.send_request(reply)
	if replies.is_empty() or replies[0]["typ"] != GameMessage.FEHLER:
		return
	if not ip.is_empty():
		ip_brake.failed(ip, now.call())
	_failed.call(peer)
