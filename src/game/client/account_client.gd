class_name AccountClient
extends Node
## Sends an account request ([AccountMessage]) to a server and reports the result:
## {konto, nick, sitzung, ablauf} on success, {feld, text} on rejection. Remote via
## [NetLink] (passwords only over wss, server code or on the home network) or to the built-in server.

signal finished(result: Dictionary)

const WAIT_SECONDS := 15.0
const INSECURE_TEXT := (
	"Passwörter gehen nur über eine gesicherte Verbindung (wss:// oder Server-Code) "
	+ "oder im Heimnetz."
)
const SILENT_TEXT := "Der Server antwortet nicht."

var _link: GameLink
## Only with the built-in server.
var _hub: ServerHub
var _left: float = WAIT_SECONDS
var _done: bool = true
## Own frame count for the built-in server.
var _frame: int = 0


## Why no password may go over [param to]; "" = it may.
static func insecure(to: ServerAddress) -> String:
	return "" if to.tls or to.is_home() else INSECURE_TEXT


## Remote: "" or the reason why it does not work.
func open_remote(address: String, port: int, with_password: bool = true) -> String:
	var to := ServerAddress.parse(address, port)
	if to == null:
		return "Die Adresse „%s“ ist unbrauchbar" % address
	if with_password and not insecure(to).is_empty():
		return INSECURE_TEXT
	var link := NetDial.dial(address, port)
	if link == null:
		return NetDial.problem(address)
	_use(link)
	return ""


## To the built-in server with [param service] (single player).
func open_local(service: AccountService) -> void:
	var core := ServerCore.new()
	core.accounts = service
	_hub = ServerHub.new(core)
	var ends := LocalLink.pair(func() -> int: return _frame)
	_hub.add_guest(ends[1])
	_use(ends[0])


func send(msg: Dictionary) -> void:
	_done = false
	_left = WAIT_SECONDS
	_link.send_request(msg)


func _use(link: GameLink) -> void:
	_link = link
	_link.message_received.connect(_on_message)
	_link.closed.connect(func(reason: String) -> void: _finish({"feld": "", "text": reason}))


func _process(delta: float) -> void:
	_frame += 1
	if _hub != null:
		_hub.tick(delta)
	if _link != null:
		_link.poll()
	if _done:
		return
	_left -= delta
	if _left <= 0.0:
		_finish({"feld": "", "text": SILENT_TEXT})


func _on_message(msg: Dictionary) -> void:
	match str(msg["typ"]):
		AccountMessage.ANGEMELDET:
			_finish(
				{
					"konto": msg["konto"],
					"nick": msg["nick"],
					"sitzung": msg["sitzung"],
					"ablauf": msg["ablauf"]
				}
			)
		AccountMessage.ABGEMELDET:
			_finish({})
		GameMessage.FEHLER:
			_finish({"feld": str(msg.get("feld", "")), "text": str(msg["text"])})


func _finish(result: Dictionary) -> void:
	if _done:
		return
	_done = true
	if _link is NetLink or _link is IrohGameLink:
		_link.close()
	finished.emit(result)
