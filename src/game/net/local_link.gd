class_name LocalLink
extends GameLink
## Verbindung im selben Prozess: zwei Enden mit je einem Postfach. Nachrichten gehen als
## JSON-Text über die „Leitung“ (keine geteilten Objekte) und werden frühestens **im
## nächsten Frame** zugestellt, nie sofort.

## Liefert die laufende Frame-Nummer; Tests setzen eine eigene.
var _frame: Callable
## Eigenes Postfach und das der Gegenseite: Einträge [Frame beim Senden, JSON-Text].
var _inbox: Array[Array] = []
var _outbox: Array[Array] = []


func _init(frame_source: Callable = Engine.get_process_frames) -> void:
	_frame = frame_source


## Zwei verbundene Enden: [Client-Ende, Server-Ende].
static func pair(frame_source: Callable = Engine.get_process_frames) -> Array[LocalLink]:
	var a := LocalLink.new(frame_source)
	var b := LocalLink.new(frame_source)
	a._outbox = b._inbox
	b._outbox = a._inbox
	return [a, b]


func send_request(msg: Dictionary) -> bool:
	var text := GameMessage.encode(msg)
	if text.is_empty():
		_drop("%s (%s)" % [str(msg.get("typ", "?")), GameMessage.problem(msg)])
		return false
	_outbox.append([int(_frame.call()), text])
	return true


## Stellt alle Nachrichten zu, die vor dem laufenden Frame gesendet wurden, in
## Sendereihenfolge. Antworten, die dabei entstehen, kommen erst im nächsten Frame an.
func poll() -> void:
	var now := int(_frame.call())
	var due: Array[String] = []
	while not _inbox.is_empty() and int(_inbox[0][0]) < now:
		due.append(str((_inbox.pop_front() as Array)[1]))
	for text: String in due:
		var msg := GameMessage.decode(text)
		if msg.is_empty():
			_drop("unlesbarer Text")
		else:
			message_received.emit(msg)
