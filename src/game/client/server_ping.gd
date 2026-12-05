class_name ServerPing
extends Node
## Antwortzeit eines Servers: baut die Verbindung auf, schickt `auskunft` und misst bis zur
## Antwort (inklusive Verbindungsaufbau). Danach trennt er wieder.

signal measured(ms: int)
## Die ganze `auskunft_antwort` (z. B. `konten_url` für die Anmeldung).
signal answered(msg: Dictionary)
signal failed

const TIMEOUT := 5.0
## Server-Codes: Auflösen, Hole Punching oder Relay brauchen länger.
const FERN_TIMEOUT := 20.0

var _link: GameLink
var _start: int = 0
var _age: float = 0.0
var _done: bool = false


func ping(address: String) -> void:
	ping_port(address, NetworkSettings.DEFAULT_PORT)


## Wie [method ping], mit Standard-Port [param port] für Adressen ohne Port.
func ping_port(address: String, port: int) -> void:
	_link = NetDial.dial(address, port)
	if _link == null:
		_finish(-1)
		return
	_start = Time.get_ticks_msec()
	_link.message_received.connect(_on_message)
	_link.closed.connect(func(_r: String) -> void: _finish(-1))
	_link.send_request(GameMessage.query(1, "ping"))


func _process(delta: float) -> void:
	if _link == null or _done:
		return
	_link.poll()
	_age += minf(delta, 1.0)
	if _age > (FERN_TIMEOUT if _link is IrohGameLink else TIMEOUT):
		_finish(-1)


func _on_message(msg: Dictionary) -> void:
	if msg["typ"] == GameMessage.AUSKUNFT_ANTWORT and not _done:
		answered.emit(msg)
		_finish(Time.get_ticks_msec() - _start)


func _finish(ms: int) -> void:
	if _done:
		return
	_done = true
	if _link != null:
		_link.close()
	if ms >= 0:
		measured.emit(ms)
	else:
		failed.emit()
