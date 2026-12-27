class_name AudioBuses
extends RefCounted
## Buses made while the game runs, under the audio lock. The audio thread looks up where every
## bus sends to by name in each mix. Two crashes on macOS (signal 11 at 0x40) happened in that
## lookup, on a name whose entry was empty; a table changed by the main thread at that moment is
## the suspected cause, not a proven one. So buses are only made here.


## Index of bus [param name] into [param target]; made if missing.
static func ensure(name: StringName, target: StringName) -> int:
	var at := AudioServer.get_bus_index(name)
	if at >= 0:
		return at
	AudioServer.lock()
	AudioServer.add_bus()
	at = AudioServer.bus_count - 1
	AudioServer.set_bus_name(at, name)
	AudioServer.set_bus_send(at, target)
	AudioServer.unlock()
	return at


## [method ensure], and the bus has no effects left.
static func bare(name: StringName, target: StringName) -> int:
	var at := ensure(name, target)
	while AudioServer.get_bus_effect_count(at) > 0:
		AudioServer.remove_bus_effect(at, 0)
	return at


## Sends the bus at [param at] into [param target] from now on.
static func send(at: int, target: StringName) -> void:
	if AudioServer.get_bus_send(at) == target:
		return
	AudioServer.lock()
	AudioServer.set_bus_send(at, target)
	AudioServer.unlock()
