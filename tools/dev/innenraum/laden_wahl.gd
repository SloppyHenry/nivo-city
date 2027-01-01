extends SceneTree
## Pictures of the shop rooms that follow the map ([StoreRefit]) in the real game, one house per
## business, and of the stairwell above them.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/innenraum/laden_wahl.gd [--modell=group/name] [--nur=business,…] [--treppe]
## Images: user://laden_wahl/*.png.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://laden_wahl/")
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/innenraum/laden_wahl_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start", OS.get_cmdline_user_args())
	quit()
