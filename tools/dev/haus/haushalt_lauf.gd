extends SceneTree
## Using the furniture of the own home with real keys: light switch, fridge, hob, tap, shower
## and tub, all through the real server. Also counts which controls a player can aim at.
##   godot --path . --resolution 1280x720 --script tools/dev/haus/haushalt_lauf.gd
## Images: res://.tmp/shots/haushalt/*.png. End: "HAUSHALT ERGEBNIS ok|FEHLER (n)".


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://haushalt_lauf/")
	# The real game start: world with build mode and game session (pause menu on Esc).
	change_scene_to_file("res://src/build/build_world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/haus/haushalt_teil.gd") as GDScript).new()
	lauf.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
