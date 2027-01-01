extends SceneTree
## Pictures on the stairs of one house in the real game: the figure stands on every flight, one
## look up, one ahead.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/innenraum/treppen_bilder.gd [--modell=group/name]
## Images: user://treppen_bilder/*.png.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://treppen_bilder/")
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/innenraum/treppen_bilder_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start", OS.get_cmdline_user_args())
	quit()
