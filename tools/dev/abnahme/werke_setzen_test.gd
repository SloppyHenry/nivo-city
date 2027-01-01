extends "res://tools/dev/abnahme/werkzeug_eingabe_test.gd"
## Map editor with real input: the wind turbine, the ruined shelter and the observatory have a card with a
## picture, and each is turned, placed, demolished and brought back by undo.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/werke_setzen_test.gd
## Output as in werkzeug_eingabe_test.gd. Untyped (--script).

const KEYS: Array[String] = [
	"arbeit/windkraftanlage", "ruine/ruine_schutzbau", "wahrzeichen/sternwarte"
]
const TURBINE := "arbeit/windkraftanlage"
## Room a model needs around it (m).
const ROOM := 75.0


func _run() -> void:
	await frames(200)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	bm = current_scene.get_node("BuildMode")
	dock = bm.dock
	map = bm.map
	input = bm.input_handler
	TestKarte.setup(bm, "werke_setzen")
	while not bm.roads.store.is_ready():
		await process_frame
	bm.houses.blocks.poll(true)
	bm.houses.actions.band_cache.get_bands(true)
	spot = _free_spot()
	check("freie Stelle", spot != Vector2.INF, str(spot))
	for model: String in KEYS:
		await _one(model)
	TestKarte.cleanup()
	print("WERKZEUG ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _one(model: String) -> void:
	var name := model.get_file()
	var listed := false
	for keys: Array in BuildingCatalog.tabs().values():
		listed = listed or model in keys
	check("%s: Karte in der Auswahl" % name, listed)
	check("%s: Vorschaubild" % name, CatalogThumbs.building(model) != null)
	await choose("house")
	bm.houses.bar.select_key(model)
	check("%s: gewählt" % name, bm.houses.house.key == model, bm.houses.house.key)
	bm.houses.house.turn = 0.0
	await key(KEY_R)
	var before: int = map.buildings_placed.size()
	await aim(spot, 260.0)
	await click(spot)
	await idle()
	await frames(3)
	check("%s: gesetzt" % name, map.buildings_placed.size() == before + 1)
	if map.buildings_placed.size() != before + 1:
		return
	var entry: Dictionary = map.buildings_placed[-1]
	check("%s: gedreht" % name, absf(fposmod(float(entry["rot"]), 90.0) - 45.0) < 0.1, entry)
	var at := Vector2(float(entry["x"]), float(entry["z"]))
	_parts(name, model, 1)
	await aim(at, 200.0)
	await frames(60)
	await shot("werk_" + name)
	await key(KEY_ESCAPE)
	await key(KEY_X)
	await key(KEY_1, true)
	await click(at)
	await idle()
	await frames(3)
	check("%s: abgerissen" % name, map.buildings_placed.size() == before)
	_parts(name, model, 0)
	await undo()
	await idle()
	await frames(3)
	check("%s: Strg+Z holt es zurück" % name, map.buildings_placed.size() == before + 1)
	_parts(name, model, 1)
	await key(KEY_ESCAPE)
	await undo()
	await idle()
	await frames(3)
	check("%s: Setzen rückgängig" % name, map.buildings_placed.size() == before)


## Rotor and nacelle come and go with the tower.
func _parts(name: String, model: String, wanted: int) -> void:
	if model != TURBINE:
		return
	var there := 0
	for n: Node in current_scene.find_children("*", "Node3D", true, false):
		there += int(n is WindTurbine and not n.is_queued_for_deletion())
	check("%s: Gondel und Rotor %d×" % [name, wanted], there == wanted, there)


func _free_spot() -> Vector2:
	for ring: int in range(0, 40):
		for i: int in 24:
			var p := Vector2.from_angle(TAU * i / 24.0) * ring * 40.0
			if not map.bounds.grow(-ROOM * 1.5).has_point(p):
				continue
			var s := MapGeometry.nearest_street(map, p)
			if not s.is_empty() and (s["pos"] as Vector2).distance_to(p) < ROOM * 1.5:
				continue
			if bm.terrain.field.is_water_at(p.x, p.y):
				continue
			if bm.houses.cells.houses_near(p, ROOM * 1.5).is_empty():
				return p
	return Vector2.INF
