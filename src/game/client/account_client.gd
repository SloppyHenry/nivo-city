class_name AccountClient
extends Node
## Schickt eine Konten-Anfrage ([AccountMessage]) an einen Server und meldet das Ergebnis:
## {konto, nick, sitzung, ablauf} bei Erfolg, {feld, text} bei Ablehnung. Fern über
## [NetLink] (Passwörter nur über wss, Server-Code oder im Heimnetz) oder an den eingebauten Server.

signal finished(result: Dictionary)

const WAIT_SECONDS := 15.0
const INSECURE_TEXT := (
	"Passwörter gehen nur über eine gesicherte Verbindung (wss:// oder Server-Code) "
	+ "oder im Heimnetz."
)
const SILENT_TEXT := "Der Server antwortet nicht."

var _link: GameLink
## Nur beim eingebauten Server.
var _hub: ServerHub
var _left: float = WAIT_SECONDS
var _done: bool = true
## Eigene Frame-Zählung für den eingebauten Server.
var _frame: int = 0


## Warum über [param to] kein Passwort gehen darf; "" = es darf.
static func insecure(to: ServerAddress) -> String:
	return "" if to.tls or to.is_home() else INSECURE_TEXT


## Fern: "" oder der Grund, warum es nicht geht.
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


## An den eingebauten Server mit [param service] (Einzelspieler).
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
