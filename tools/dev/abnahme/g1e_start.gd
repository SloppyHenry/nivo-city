extends SceneTree
## Startet [code]g1e_client.gd[/code] erst, wenn die Autoloads stehen (siehe g1b_start.gd).


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var script: GDScript = load("res://tools/dev/abnahme/g1e_client.gd")
	root.add_child(script.new())
