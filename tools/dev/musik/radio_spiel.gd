extends SceneTree
## The radio in the real game: getting into a car after a silent while, tuning with real key and
## pad events, several track changes in a row, headphones on foot.
##   godot --path . --resolution 1280x720 --script tools/dev/musik/radio_spiel.gd
## Images: user://radio_spiel/*.png. End: "RADIO SPIEL ERGEBNIS".

const SHOTS := "user://radio_spiel/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	var lauf: Node = (load("res://tools/dev/musik/radio_spiel_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
