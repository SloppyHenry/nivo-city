extends "res://tests/test_case.gd"
## Subway tool of the map editor without a window: what the native side tells the editor, the
## surroundings, names, marks, models and the findings in the map check.

const Metro := preload("res://tests/unit/test_map_metro.gd")
const Town := preload("res://tools/dev/ubahn/metro_map.gd")


func _native() -> RefCounted:
	var out: RefCounted = ClassDB.instantiate(MetroSession.NATIVE)
	out.call(&"set_map", Metro.around())
	out.call(&"set_magnet", false)
	out.call(&"load_map", JSON.stringify(Metro.metro()))
	return out


func _doc(native: RefCounted) -> Dictionary:
	return JSON.parse_string(native.call(&"stored") as String)


func test_places_and_reasons() -> void:
	var n := _native()
	n.call(&"refresh")
	var p: PackedFloat64Array = n.call(&"places", false)
	assert_eq(p.size(), 3 * 4 * MetroMarks.PLACE, "vier Plätze je Bahnhof")
	var at := Vector2(p[2], p[4])
	assert_eq(MetroMarks.exit_at(p, at + Vector2(1.0, 1.0)), 0)
	assert_eq(MetroMarks.exit_at(p, at + Vector2(0.0, 300.0)), -1)
	n.call(&"exit_toggle", int(p[0]), int(p[1]))
	assert_eq((_doc(n)["bahnhoefe"][0]["aufgaenge"] as Array).size(), 3)
	n.call(&"exits_auto", int(p[0]))
	assert_eq((_doc(n)["bahnhoefe"][0]["aufgaenge"] as Array).size(), 4)


func test_section_and_depth() -> void:
	var n := _native()
	n.call(&"refresh")
	var id := int(_doc(n)["strecken"][0]["id"])
	var s: PackedFloat64Array = n.call(&"section", id)
	assert_true(s.size() > 20 * MetroSection.ROW, "dichte Stützstellen")
	assert_eq(s[2], 0.0, "Straße auf Null")
	assert_true(MetroSection.summary(s).contains("m tief"), MetroSection.summary(s))
	var what: PackedFloat64Array = n.call(&"place_at", id, 120.0)
	assert_eq(int(what[0]), MetroHand.TRACK)
	var y: float = n.call(&"sink", what, -2.0)
	assert_true(y < -7.0, "tiefer: %s" % y)
	var ray: PackedFloat64Array = n.call(
		&"pick_ray", Vector3(-250.0, 100.0, 0.0), Vector3(0.0, -1.0, 0.0), 6.0
	)
	assert_eq(ray.size(), 5, "Treffer mit Höhe")


func test_lines_change() -> void:
	var n := _native()
	assert_true(n.call(&"line_run", 1, -1, 0))
	assert_eq(float(_doc(n)["linien"][0]["takt"]), 105.0, "ein Schritt öfter")
	assert_true(n.call(&"line_look", 1, "Ring", "ff2fd0"))
	assert_eq(str(_doc(n)["linien"][0]["name"]), "Ring")
	assert_eq(MetroText.train(str(_doc(n)["linien"][0]["zug"])), "Standard")
	assert_true(n.call(&"line_train", 1, "modern"))
	assert_false(n.call(&"line_train", 1, "dampf"))
	assert_eq(MetroText.train(str(_doc(n)["linien"][0]["zug"])), "Modern")
	var stop := int(_doc(n)["linien"][0]["halte"][0])
	assert_eq(int(n.call(&"line_new", stop)), 2)
	n.call(&"line_remove", 1)
	assert_eq((_doc(n)["linien"] as Array).size(), 1)


func test_findings_can_be_mended() -> void:
	var n := _native()
	assert_eq((n.call(&"findings") as Array).size(), 0, "nichts auszusetzen")
	n.call(
		&"set_map", {"w_info": Metro.around()["w_info"], "w_heights": Metro.around()["w_heights"]}
	)
	var wide := Metro.around()
	wide["road_info"] = PackedFloat32Array([11.0, 16.0, 0.0, 1.0, 1.0])
	n.call(&"set_map", wide)
	var all: Array = n.call(&"findings")
	assert_false(all.is_empty(), "Aufgänge auf der Fahrbahn")
	assert_true(all[0].has("fix") and all[0].has("text") and all[0].has("where"))


func test_names_come_from_the_town() -> void:
	var map := MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 7, "Probe")
	map.places.append({"art": "park", "x": 50.0, "z": 0.0, "name": "Stadtpark"})
	var taken: Array[String] = []
	assert_eq(MetroNames.suggest(map, Vector2(0, 0), taken), "Stadtpark")
	taken.append("Stadtpark")
	assert_eq(MetroNames.suggest(map, Vector2(0, 0), taken), "Stadtpark 2")
	assert_eq(MetroNames.suggest(map, Vector2(900, 0), taken), "")


func test_open_station_model() -> void:
	var mesh := MetroLooks.module("mittel", "fliesen", NeonPalette.NEON_CYAN)
	assert_eq(mesh.get_surface_count(), 1, "eine Fläche")
	assert_true(mesh.get_aabb().end.y <= MetroLooks.CUT + 0.01, "oben offen")
	var parts := MetroLooks.parts(48.0, "beton", NeonPalette.NEON_CYAN)
	assert_eq(parts.size(), 3)


func test_surroundings_match_the_map() -> void:
	var map := MapStore.load_map(MapSource.NEONTAL_DIR)
	var around := MetroSurroundings.of(map, TerrainCodec.decode(map.terrain))
	var roads: Array = around["roads"]
	var info: PackedFloat32Array = around["road_info"]
	assert_true(roads.size() > 100)
	assert_eq(info.size(), roads.size() * 5, "fünf Werte je Straße")


func test_map_check_names_the_subway() -> void:
	var map := MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 7, "Probe")
	map.metro = Metro.metro()
	# A street that runs over the stairs of one side.
	for x: float in [-480.0, 480.0]:
		map.nodes.append({"id": map.nodes.size(), "x": x, "z": 13.0, "y": 0.0})
	Town._street(map, 0, 1, "MAIN")
	var ids := MapCheck.run(map).map(func(f: Dictionary) -> String: return str(f["text"]))
	assert_true(
		ids.any(func(t: String) -> bool: return t.contains("Aufgang") or t.contains("Aufgäng")),
		"Straße über den Treppen: %s" % [ids]
	)


func test_texts() -> void:
	assert_eq(MetroText.headway(90.0), "1:30 min")
	assert_eq(MetroText.headway(120.0), "2 min")
	assert_eq(MetroText.depth(-7.5, 0.0), "7,5 m tief")
	assert_eq(MetroText.findings([] as Array[Dictionary]), "Alles in Ordnung")


func test_trains_run_in_the_view() -> void:
	var traffic := MetroTraffic.new()
	traffic.use(Metro.metro())
	assert_true(traffic.count() > 0, "Züge")
	var paint: Array[Color] = []
	var first := traffic.cars(10.0, paint)
	assert_true(first.size() >= traffic.count() * 2, "Wagen: %d" % first.size())
	assert_eq(paint.size(), first.size(), "Farbe je Wagen")
	assert_true(first[0].origin.y < -1.0, "unter der Straße")
	var gone := false
	for t: int in 30:
		var at := traffic.cars(10.0 + t * 5.0, paint)[0].origin
		gone = gone or at.distance_to(first[0].origin) > 50.0
	assert_true(gone, "Zug fährt")
	traffic.show_at(10.0)
	traffic.use({})
	assert_eq(traffic.count(), 0)
	traffic.free()
