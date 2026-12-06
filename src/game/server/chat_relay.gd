class_name ChatRelay
extends RefCounted
## Chat on the server: checks `chat_senden` (on/off, muted, length, rate) and distributes `chat` to
## all connected players. Reports every line through [signal said] (the admin service stores them).

## [param player_id] said [param text]; [param id] is the line number.
signal said(id: int, player_id: String, name: String, text: String)

## At most this many lines per player in [constant WINDOW] seconds.
const PER_WINDOW := 5
const WINDOW := 10.0
const ERR_CHAT := "chat"

var enabled: bool = true
## Account ID → muted until (Unix seconds).
var muted: Dictionary[String, float] = {}
## Time source (Unix seconds); tests set their own.
var now: Callable = func() -> float: return Time.get_unix_time_from_system()
var _recent: Dictionary[String, Array] = {}
var _next_id: int = 1


## Responses to [param msg] from [param player_id]: lines to everyone or an error.
func take(
	msg: Dictionary, player_id: String, name: String, online: Array[String]
) -> Array[Dictionary]:
	var text := ChatMessage.clean(str(msg["text"]))
	var problem := _problem(player_id, text)
	if not problem.is_empty():
		return [GameMessage.error(ERR_CHAT, problem, msg)]
	var id := _next_id
	_next_id += 1
	said.emit(id, player_id, name, text)
	return lines(id, player_id, name, text, online)


## One line to all [param online]; empty [param from] = message from the server.
func lines(
	id: int, from: String, name: String, text: String, online: Array[String]
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for to: String in online:
		out.append(ChatMessage.line(to, id, from, name, text))
	return out


## Next line number for messages from the server.
func next_id() -> int:
	_next_id += 1
	return _next_id - 1


func _problem(player_id: String, text: String) -> String:
	var t: float = now.call()
	if not enabled:
		return "Der Chat ist auf diesem Server abgeschaltet."
	if text.is_empty():
		return "Leere Nachricht."
	if muted.get(player_id, 0.0) > t:
		return "Du bist stummgeschaltet."
	var recent: Array = _recent.get(player_id, []).filter(
		func(s: float) -> bool: return t - s < WINDOW
	)
	if recent.size() >= PER_WINDOW:
		return "Bitte langsamer schreiben."
	recent.append(t)
	_recent[player_id] = recent
	return ""
