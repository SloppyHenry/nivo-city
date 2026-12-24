extends SceneTree
## Memory of the real game while cars change: at rest, workshop opened and closed, cars shown on
## the turntable, builds bought. A leak shows as a count that keeps growing over equal rounds.
##   godot --headless --path . -s res://tools/tuning/speicher.gd   (window: with video memory)
## Lines: "SPEICHER <step> ...", see speicher_lauf.gd.

const SHOTS := "res://.tmp/speicher/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var probe: Node = (load("res://tools/tuning/speicher_lauf.gd") as GDScript).new()
	root.add_child(probe)
	await probe.call(&"start")
	quit()
