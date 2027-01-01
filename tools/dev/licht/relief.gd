extends SceneTree
## Sidewalk slabs without and with relief ([PavingRelief]) side by side, in
## clear weather and in rain, with the time a frame takes.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/licht/relief.gd [--orte] [--karte=<folder of a map>]
## Images: user://relief/*.png.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://relief/")
	var args := OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.begins_with("--karte="):
			var source: GDScript = load("res://src/world/maps/map_source.gd")
			source.set(&"active_dir", ProjectSettings.globalize_path(arg.trim_prefix("--karte=")))
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/licht/relief_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start", args)
	quit()
