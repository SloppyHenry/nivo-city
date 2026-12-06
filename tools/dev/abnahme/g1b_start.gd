extends SceneTree
## Starts [code]g1b_client.gd[/code] only once the autoloads are up (otherwise the game classes
## can't be compiled in the `--script` run). For the call see there.


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var script: GDScript = load("res://tools/dev/abnahme/g1b_client.gd")
	root.add_child(script.new())
