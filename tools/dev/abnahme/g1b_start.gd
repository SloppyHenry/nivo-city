extends SceneTree
## Startet [code]g1b_client.gd[/code] erst, wenn die Autoloads stehen (sonst lassen sich
## die Spielklassen im `--script`-Lauf nicht übersetzen). Aufruf siehe dort.


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var script: GDScript = load("res://tools/dev/abnahme/g1b_client.gd")
	root.add_child(script.new())
