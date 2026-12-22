extends SceneTree
## Wheels of the AI cars in the running game: a camera follows cars of several types, takes
## pictures and prints the state of the wheel batches ([VehicleWheels]).
##   godot --path . --script tools/dev/fahrzeuge/traffic_wheels.gd
## Images: tools/dev/fahrzeuge/shots/verkehr_*.png (not committed). End: "RAEDER fertig".


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", "user://traffic_wheels/")
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/fahrzeuge/traffic_wheels_run.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
