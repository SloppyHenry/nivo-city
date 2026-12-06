class_name LoadReport
extends RefCounted
## Progress messages of long, synchronous build steps to the loading screen. Without
## a receiver (tools, tests) nothing happens.

## Receiver `func(text: String, fraction: float)`; empty = nobody is listening.
static var sink: Callable = Callable()


## Reports step [param text] at overall progress [param fraction] (0..1).
static func step(text: String, fraction: float) -> void:
	if sink.is_valid():
		sink.call(text, fraction)
