extends SceneTree
## Street engine test track in a window (daylight): times, seam numbers per piece,
## pictures in `.tmp/shots/p7_<tag>_*.png`.
##   godot --path . --script tools/dev/abnahme/p7_strassen_engine.gd [-- <tag> [neontal] [alt]]
## <tag>: name of the run (default "vorher"); "neontal": measure the editor map instead
## of the test track; "alt": old clipped meshing (before the street engine rebuild).
## Last line "P7 ERGEBNIS sauber|unsauber".
## Untyped: the run (`p7_run.gd`) is loaded only after the autoloads stand.


func _initialize() -> void:
	_go()


func _go() -> void:
	await process_frame
	await process_frame
	var args := OS.get_cmdline_user_args()
	var tag: String = args[0] if args.size() > 0 else "vorher"
	var script := "p7_run.gd"
	if args.has("alt"):
		var sweep: Script = load("res://src/world/streets/street_sweep.gd")
		sweep.set("enabled", false)
	if args.has("neontal"):
		script = "p7_neontal.gd"
		for f: String in DirAccess.get_files_at("user://cache"):
			if f.begins_with("gelaendestrassen") or f.begins_with("streets"):
				DirAccess.remove_absolute("user://cache".path_join(f))
		change_scene_to_file("res://src/build/build_world.tscn")
		while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
			await process_frame
		AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var runner: RefCounted = load("res://tools/dev/abnahme/" + script).new()
	var code: int = await runner.call("run", self, tag)
	print("P7 ERGEBNIS %s" % ("sauber" if code == 0 else "unsauber"))
	quit(code)
