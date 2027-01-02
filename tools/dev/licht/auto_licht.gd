extends SceneTree
## Light of the cars, the light volumes and the shaders ([CarLight]) side by side, in
## clear weather and in rain, with the time a frame takes.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/licht/auto_licht.gd
## With --ampel: cars waiting at a light ([code]auto_ampel.gd[/code]).
## Images: user://auto_licht/*.png.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://auto_licht/")
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var waiting := OS.get_cmdline_user_args().has("--ampel")
	var path := "res://tools/dev/licht/%s.gd" % ("auto_ampel" if waiting else "auto_licht_lauf")
	var lauf: Node = (load(path) as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
