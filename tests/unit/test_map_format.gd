extends "res://tests/test_case.gd"
## Tests für das Kartenformat v1: Laden, Speichern, Rundreise, kaputte Dateien.

const TMP := "user://karten_test"


func after_each() -> void:
	DirAccess.remove_absolute(TMP + "/karte.json")
	DirAccess.remove_absolute(TMP)


func _small() -> MapData:
	var m := MapData.new()
	m.map_name = "Klein"
	m.size = Vector2(100, 80)
	m.bounds = Rect2(-50, -40, 100, 80)
	m.half_extent = 50.0
	m.nodes = [{"id": 0, "x": 0.0, "z": 0.0, "y": 0.0}, {"id": 1, "x": 10.0, "z": 0.0, "y": 1.5}]
	m.segments = [
		{
			"id": 0,
			"a": 0,
			"b": 1,
			"class": "GRID",
			"kind": "strasse",
			"name": "A",
			"points": [[5.0, 1.0, 0.5]]
		}
	]
	m.areas = [{"name": "X", "rect": [-50.0, -40.0, 50.0, 40.0], "polygon": []}]
	m.buildings_placed = [{"key": "hochhaeuser/artdeco", "x": 1.0, "z": 2.0, "rot": 90.0}]
	m.buildings_removed = [{"x": 3.0, "z": 4.0}]
	return m


func _doc() -> Dictionary:
	return JSON.parse_string(JSON.stringify(MapCodec.to_dict(_small()))) as Dictionary


func test_valid_small_map() -> void:
	assert_eq(MapValidator.validate(_doc()).size(), 0)


func test_roundtrip_through_file() -> void:
	var m := _small()
	assert_true(MapStore.save_map(m, TMP), str(MapStore.last_errors))
	var back := MapStore.load_map(TMP)
	assert_true(back != null, str(MapStore.last_errors))
	assert_eq(back.map_name, "Klein")
	assert_eq(back.nodes.size(), 2)
	assert_eq(back.segments.size(), 1)
	assert_eq(back.buildings_placed.size(), 1)
	assert_eq(back.bounds, m.bounds)
	assert_eq(MapCodec.to_dict(back), JSON.parse_string(JSON.stringify(MapCodec.to_dict(m))))


func test_segment_becomes_polyline() -> void:
	var plan := MapPlan.to_plan(_small(), GroundHeight.new())
	assert_eq(plan.roads.size(), 1)
	assert_eq(plan.roads[0].points.size(), 3)
	assert_eq(plan.roads[0].points[1], Vector3(5.0, 0.5, 1.0))
	assert_eq(plan.roads[0].points[2], Vector3(10.0, 1.5, 0.0))


func test_missing_file() -> void:
	assert_true(MapStore.load_map("user://gibt_es_nicht") == null)
	assert_true(MapStore.last_errors.size() > 0)


func test_garbage_file_is_rejected() -> void:
	DirAccess.make_dir_recursive_absolute(TMP)
	var f := FileAccess.open(TMP + "/karte.json", FileAccess.WRITE)
	f.store_string("das ist kein json {{{")
	f.close()
	assert_true(MapStore.load_map(TMP) == null)


func test_newer_version_is_rejected() -> void:
	var d := _doc()
	d["version"] = 99
	assert_true(MapValidator.validate(d).size() > 0)


func test_bad_types_and_limits() -> void:
	var d := _doc()
	(d["knoten"] as Array)[0]["x"] = "viel"
	assert_true(MapValidator.validate(d).size() > 0, "Text statt Zahl")
	d = _doc()
	(d["knoten"] as Array)[0]["x"] = 1.0e9
	assert_true(MapValidator.validate(d).size() > 0, "außerhalb der Weltgrenze")
	d = _doc()
	(d["segmente"] as Array)[0]["b"] = 77
	assert_true(MapValidator.validate(d).size() > 0, "Knoten fehlt")
	d = _doc()
	(d["segmente"] as Array)[0]["class"] = "res://boese.gd"
	assert_true(MapValidator.validate(d).size() > 0, "unbekannte Klasse")
	d = _doc()
	(d["gebaeude"]["gesetzt"] as Array)[0]["key"] = "../../boese"
	assert_true(MapValidator.validate(d).size() > 0, "Modellname mit Pfad")


func test_missing_sections_are_rejected() -> void:
	var d := _doc()
	d.erase("segmente")
	assert_true(MapValidator.validate(d).size() > 0)
	assert_true(MapValidator.validate({}).size() > 0)


func test_user_dir_blocks_path_escape() -> void:
	assert_eq(MapStore.user_dir("../x"), "")
	assert_eq(MapStore.user_dir("mein-ort_1"), "user://karten/mein-ort_1")


func test_oversize_file_is_rejected() -> void:
	DirAccess.make_dir_recursive_absolute(TMP)
	var f := FileAccess.open(TMP + "/karte.json", FileAccess.WRITE)
	f.store_string(" ".repeat(MapData.MAX_BYTES + 1))
	f.close()
	assert_true(MapStore.load_map(TMP) == null)
