extends SceneTree
## Tries out the wind turbine in the game on a small map with six of them: through the door, up
## with the hoist and the ladders, every lever, the ride on the turning nacelle, pictures.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/windrad/windrad_probe.gd [part …]
## Parts: weg, geraete, bilder, zeit (default: all).
## Pictures: `.tmp/shots/windrad/`. End: "WINDRAD ERGEBNIS ok|FEHLER".

const DIR := "user://karten_e2e/windrad_probe"


func _initialize() -> void:
	var lauf := load("res://tools/dev/windrad/windrad_probe_lauf.gd") as GDScript
	var run := lauf.new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(
		&"isolate", "user://windrad/"
	)
	_use_map()
	change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()


## A small empty map with six turbines in a row.
static func _use_map() -> void:
	var templates: Object = load("res://src/build/maps/map_templates.gd")
	var store: Object = load("res://src/world/maps/map_store.gd")
	store.call(&"save_map", templates.call(&"create", &"hauptachsen", 2, 1, "Windrad"), DIR)
	var path := DIR.path_join("karte.json")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	# The helpers wait for the night life, which needs a house with people.
	var club := {"key": "wachen/bld_klinik", "x": -150.0, "z": 150.0, "rot": 0.0}
	data["gebaeude"]["gesetzt"].append(club)
	for i: int in 6:
		var place := {
			"key": "arbeit/windkraftanlage", "x": 300.0, "z": 150.0 + 60.0 * i, "rot": 0.0
		}
		if i > 0:
			place["x"] = 300.0 + 105.0 * (i % 2)
		data["gebaeude"]["gesetzt"].append(place)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	(load("res://src/world/maps/map_source.gd") as GDScript).set(&"active_dir", DIR)
