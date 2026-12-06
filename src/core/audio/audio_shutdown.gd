class_name AudioShutdown
extends RefCounted
## Cleans up all sound players before quitting: stopped players free their
## internal playback objects, otherwise Godot prints exit warnings.


## Stops all [AudioStreamPlayer] descendants of [node] (recursively) and
## returns the number of stopped players.
static func stop_all(node: Node) -> int:
	var count: int = 0
	for child: Node in node.get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).stop()
			count += 1
		count += stop_all(child)
	return count
