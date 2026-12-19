extends SceneTree
## Pets in the real game: adopts every kind, shows the pet corner at home, the pet screen,
## feeds and pets, and walks with pets on the street; checks that the section is saved.
##   godot --path . --resolution 1280x720 --script tools/dev/haustiere/haustier_spiel.gd
## Images: user://haustier_spiel/*.png. End: "HAUSTIER SPIEL ERGEBNIS".

const SHOTS := "user://haustier_spiel/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	var lauf: Node = (load("res://tools/dev/haustiere/haustier_spiel_lauf.gd") as GDScript).new()
	root.add_child(lauf)
	await lauf.call(&"start")
	quit()
