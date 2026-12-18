extends SceneTree
## Parked cars and the own car in the real game (Roadmap phase 16): parked city cars appear,
## the own car stands at a kerb, the figure walks there, gets in (E), drives, gets out, the car
## stays and the server knows place and facing; a city car is locked. (Keeping the place over
## saving is checked by tests/unit/test_own_car.gd.)
##   godot --path . --resolution 1280x720 --script tools/dev/parken/parken_spiel.gd
## Images: user://parken_spiel/*.png. End: "PARKEN ERGEBNIS ok|FEHLER (n)".

const SHOTS := "user://parken_spiel/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var lauf: Node = (load("res://tools/dev/parken/parken_spiel_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
