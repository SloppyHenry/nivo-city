class_name LocalLink
extends GameLink
## Connection within the same process: two ends with one mailbox each. Messages go over the
## "wire" as JSON text (no shared objects) and are delivered **in the next frame** at the
## earliest, never immediately.

## Returns the current frame number; tests set their own.
var _frame: Callable
## Own mailbox and the other side's: entries [frame when sent, JSON text].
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


## Delivers all messages sent before the current frame, in
## send order. Responses created in the process only arrive in the next frame.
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
