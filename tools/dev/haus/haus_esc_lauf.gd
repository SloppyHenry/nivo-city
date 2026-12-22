extends SceneTree
## Esc in the own home: every mode opened with the real use key (pet screen, seat, editor,
## photo, mirror) is left again with the real Esc, without the pause menu on the same press.
##   godot --path . --resolution 1280x720 --script tools/dev/haus/haus_esc_lauf.gd
## Images: res://.tmp/shots/haus_esc/*.png. End: "HAUS ESC ERGEBNIS ok|FEHLER (n)".


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://haus_esc_lauf/")
	# The real game start: world with build mode and game session (pause menu on Esc).
	change_scene_to_file("res://src/build/build_world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/haus/haus_esc_teil.gd") as GDScript).new()
	lauf.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
