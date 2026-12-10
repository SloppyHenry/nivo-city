extends SceneTree
## Interiors in the real game: starts the world in play mode,
## walks the player figure into an enterable building, rides the elevator, measures
## frame times and takes pictures.
##   godot --always-on-top --path . --resolution 1280x720 --script tools/dev/innenraum/innen_spiel.gd \
##     -- [--ohne-bilder]
## Images: user://innen_spiel/*.png. End: measurement table, "INNEN SPIEL ERGEBNIS".

const SHOTS := "user://innen_spiel/"

var _args := OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


## Game classes are only loaded after the first frame: before that the autoloads
## are missing and the scripts do not compile.
func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	var lauf: Node = (load("res://tools/dev/innenraum/innen_spiel_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start", not _args.has("--ohne-bilder"))
	quit()
