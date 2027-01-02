extends SceneTree
## Tries out the observatory in the game on a small map: through all doors, up the stairs and onto
## the terrace, every button, window and switch with the use key, pictures by day and night.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/sternwarte/observatory_probe.gd
## Behind it parts to run alone: weg, geraete, bilder, zeit. Pictures: `.tmp/shots/sternwarte/`.
## `neontal`: the one of the bundled city instead (parts weg, sitzen, geraete, spieler, bilder, zeit).
## End: "STERNWARTE ERGEBNIS ok|FEHLER".

const DIR := "user://karten_e2e/sternwarte_probe"


func _initialize() -> void:
	var city := OS.get_cmdline_user_args().has("neontal")
	var file := "observatory_city_run.gd" if city else "observatory_probe_lauf.gd"
	var lauf := load("res://tools/dev/sternwarte/" + file) as GDScript
	var run := lauf.new() as Node
	root.add_child(run)
	(load("res://tools/dev/innenraum/innen_start.gd") as GDScript).call(
		&"isolate", "user://sternwarte/"
	)
	if city:
		(load("res://tools/dev/rides/wheel_map.gd") as GDScript).call(&"start_game", self)
	else:
		_use_map()
		change_scene_to_file("res://src/world/world.tscn")
	await run.call(&"start")
	quit()


static func _use_map() -> void:
	var templates: Object = load("res://src/build/maps/map_templates.gd")
	var store: Object = load("res://src/world/maps/map_store.gd")
	store.call(&"save_map", templates.call(&"create", &"hauptachsen", 2, 1, "Sternwarte"), DIR)
	var path := DIR.path_join("karte.json")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	# The helpers wait for the night life, which needs a house with people.
	for e: Array in [["wachen/bld_klinik", -150.0], ["wahrzeichen/sternwarte", 300.0]]:
		var place := {"key": e[0], "x": e[1], "z": 150.0, "rot": 0.0}
		data["gebaeude"]["gesetzt"].append(place)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	(load("res://src/world/maps/map_source.gd") as GDScript).set(&"active_dir", DIR)
