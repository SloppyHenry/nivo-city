class_name JoinProbe
extends Node
## Fragt vor dem Beitritt beim Server nach Karte und Platz und trennt wieder.

## [param map] ist die Karte des Servers.
signal answered(map: Dictionary)
signal failed(text: String)

const TIMEOUT := 10.0

var _link: GameLink
var _age: float = 0.0
var _done: bool = false


## Frage über [param link] für den Spielernamen [param player_name].
func ask(link: GameLink, player_name: String) -> void:
	if link == null:
		_finish("Diese Adresse ist unbrauchbar", {})
		return
	_link = link
	_link.message_received.connect(_on_message)
	_link.closed.connect(func(reason: String) -> void: _finish(reason, {}))
	_link.send_request(GameMessage.query(1, PlayerName.id_of(player_name)))


func _process(delta: float) -> void:
	if _link == null:
		return
	_link.poll()
	if _done:
		return
	_age += minf(delta, 1.0)
	if _age > TIMEOUT:
		_finish(NetLink.NO_ANSWER, {})


func _on_message(msg: Dictionary) -> void:
	if msg["typ"] == GameMessage.FEHLER:
		_finish(str(msg["text"]), {})
	elif msg["typ"] == GameMessage.AUSKUNFT_ANTWORT:
		_finish(str(msg["grund"]), msg["karte"])


## Leerer [param problem] meldet Erfolg.
func _finish(problem: String, map: Dictionary) -> void:
	if _done:
		return
	_done = true
	if _link != null:
		_link.close()
	if problem.is_empty():
		answered.emit(map)
	else:
		failed.emit(problem)
