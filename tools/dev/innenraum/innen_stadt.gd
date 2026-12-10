extends SceneTree
## Walks into one building of every house model in the real game and out again.
##   godot --always-on-top --path . --resolution 1280x720 --script tools/dev/innenraum/innen_stadt.gd \
##     -- [--bilder] [--nur=name,name] [--ohne-innen]
## Images: user://innen_stadt/*.png. End: one line per model, "INNEN STADT ERGEBNIS".


func _initialize() -> void:
	_run.call_deferred()


## Game classes are only loaded after the first frame: before that the autoloads
## are missing and the scripts do not compile.
func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://innen_stadt/")
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	var lauf: Node = (load("res://tools/dev/innenraum/innen_stadt_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start", OS.get_cmdline_user_args())
	quit()
