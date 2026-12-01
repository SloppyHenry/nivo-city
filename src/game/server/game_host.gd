class_name GameHost
extends Node
## Der Server in der Spielwelt: besitzt [ServerCore] und das Server-Ende der Verbindung
## und treibt beide je Frame. Pausiert mit dem Szenenbaum. Im Einzelspieler holt die
## Sitzung hier den Server-Teil des Spielstands ([method snapshot], [method restore]).

var _core := ServerCore.new()
var _link: GameLink


## Verbindet das Server-Ende [param link]; Testbuchungen nur in Entwickler-Builds.
func setup(link: GameLink) -> void:
	_link = link
	_link.message_received.connect(_on_message)
	_core.allow_test_booking = OS.is_debug_build()


## Erst die Uhr, dann die Post.
func _process(delta: float) -> void:
	if _link == null:
		return
	_send(_core.tick(delta))
	_link.poll()


## Abschnitte `profil`, `geld`, `uhr` des Einzelspielers für den Spielstand.
func snapshot() -> Dictionary:
	return _core.state_of(GameMessage.LOCAL_PLAYER)


## Server-Teil eines Spielstands übernehmen; der Client erfährt es per Nachricht.
func restore(data: Dictionary) -> void:
	_send(_core.restore(GameMessage.LOCAL_PLAYER, data))


## Uhr laufen lassen (Spiel) oder anhalten (Laden, Bauen).
func set_clock_running(running: bool) -> void:
	_core.clock.paused = not running


func _on_message(msg: Dictionary) -> void:
	_send(_core.handle(msg))


func _send(messages: Array[Dictionary]) -> void:
	for msg: Dictionary in messages:
		_link.send_request(msg)
