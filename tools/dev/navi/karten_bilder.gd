extends SceneTree
## Pictures of the three maps in the real game: whole city, close up, minimap, taxi map.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/navi/karten_bilder.gd <label> [map folder] [size=1280x800]
## Images: .tmp/karten/<label>_*.png


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := Array(OS.get_cmdline_user_args().slice(1)).filter(
		func(a: String) -> bool: return not a.begins_with("size=")
	)
	var label: String = args[0] if not args.is_empty() else "bild"
	DirAccess.make_dir_recursive_absolute("res://.tmp/karten")
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", "user://k")
	if args.size() > 1:
		MapSource.active_dir = args[1]
		MapSource.reset()
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/navi/karten_bilder_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start", label, args.size() > 1)
	quit()
