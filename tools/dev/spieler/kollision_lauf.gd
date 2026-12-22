extends SceneTree
## Solid things in the real game: walking against a standing car, a lamp and a tree, driving
## against a lamp and a tree, getting out next to a wall.
##   godot --path . --resolution 1280x720 --script tools/dev/spieler/kollision_lauf.gd
## Images: res://.tmp/shots/kollision/*.png. End: "KOLLISION ERGEBNIS ok|FEHLER (n)".


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://kollision_lauf/")
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/spieler/kollision_lauf_teil.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
