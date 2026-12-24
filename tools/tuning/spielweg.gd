extends SceneTree
## The whole way of the car workshop in the real game (window): from the picture beside the
## apartment's door with key presses through buying a car and parts, out to the own car on the
## street, get in, drive, park.
##   godot --path . --resolution 1280x720 -s res://tools/tuning/spielweg.gd
## Pictures: .tmp/spielweg/. End: "SPIELWEG ERGEBNIS ok|FEHLER".

const SHOTS := "res://.tmp/spielweg/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	(load("res://src/game/save_launcher.gd") as GDScript).call(&"begin", "")  # like "new game"
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var way: Node = (load("res://tools/tuning/spielweg_lauf.gd") as GDScript).new()
	root.add_child(way)
	await way.call(&"start")
	quit()
