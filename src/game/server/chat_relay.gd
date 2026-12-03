class_name ChatRelay
extends RefCounted
## Chat am Server: prüft `chat_senden` (an/aus, stumm, Länge, Rate) und verteilt `chat` an
## alle Verbundenen. Meldet jede Zeile über [signal said] (Server-Verwaltung speichert sie).

## [param player_id] hat [param text] gesagt; [param id] ist die Nummer der Zeile.
signal said(id: int, player_id: String, name: String, text: String)

## Höchstens so viele Zeilen je Spieler in [constant WINDOW] Sekunden.
const PER_WINDOW := 5
const WINDOW := 10.0
const ERR_CHAT := "chat"

var enabled: bool = true
## Konto-ID → stumm bis (Unix-Sekunden).
var muted: Dictionary[String, float] = {}
## Zeitquelle (Unix-Sekunden); Tests setzen eine eigene.
var now: Callable = func() -> float: return Time.get_unix_time_from_system()
var _recent: Dictionary[String, Array] = {}
var _next_id: int = 1


## Antworten auf [param msg] von [param player_id]: Zeilen an alle oder ein Fehler.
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


## Eine Zeile an alle [param online]; [param from] leer = Meldung des Servers.
func lines(
	id: int, from: String, name: String, text: String, online: Array[String]
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for to: String in online:
		out.append(ChatMessage.line(to, id, from, name, text))
	return out


## Nächste Zeilennummer für Meldungen des Servers.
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
