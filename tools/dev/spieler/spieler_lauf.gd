extends SceneTree
## Player interaction in the real game: getting out of the own car and using things again
## (car, shop), jumping, idle gestures in the cold, and in the own home the shared key-cap
## prompt, sitting on a chair and the sofa, the stove.
##   godot --path . --resolution 1280x720 --script tools/dev/spieler/spieler_lauf.gd
## Images: res://.tmp/shots/spieler/*.png. End: "SPIELER ERGEBNIS ok|FEHLER (n)".


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://spieler_lauf/")
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/spieler/spieler_lauf_teil.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
