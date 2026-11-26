extends "res://tests/test_case.gd"
## B3: Einrasten, Kurve, Rundreise Bauen → Speichern → Laden.


func after_each() -> void:
	TestTmp.clean()


func _map() -> MapData:
	var m := MapData.new()
	m.map_name = "t"
	m.nodes = [
		{"id": 0, "x": 0.0, "z": 0.0, "y": 0.0},
		{"id": 1, "x": 100.0, "z": 0.0, "y": 0.0},
	]
	m.segments = [
		{"id": 0, "a": 0, "b": 1, "class": "GRID", "kind": "strasse", "name": "", "points": []}
	]
	return m


func test_snap_to_node() -> void:
	var m := _map()
	var s := RoadSnap.snap(m, RoadSnap.build_index(m), Vector2(2, 3), null, false, 8.0)
	assert_eq(s["pos"], Vector2(0, 0))


func test_snap_free_length_multiple_of_8() -> void:
	var m := _map()
	var s := RoadSnap.snap(m, RoadSnap.build_index(m), Vector2(51, 70), Vector2(50, 50), false, 4.0)
	var len := (s["pos"] as Vector2).distance_to(Vector2(50, 50))
	assert_true(absf(len - 8.0 * roundf(len / 8.0)) < 0.01 or s.has("kind"))


func test_bezier_endpoints_and_radius() -> void:
	var line := RoadCurve.bezier(Vector2(0, 0), Vector2(50, 0), Vector2(50, 50))
	assert_eq(line[0], Vector2(0, 0))
	assert_eq(line[line.size() - 1], Vector2(50, 50))
	assert_true(RoadCurve.min_radius(line) > 5.0)


func test_roundtrip_save_load() -> void:
	var m := _map()
	RoadEdit.add_polyline(m, PackedVector2Array([Vector2(50, 40), Vector2(50, 0)]), "GRID")
	var dir := "user://karten_test/_test_b3"
	assert_true(MapStore.save_map(m, dir))
	var back := MapStore.load_map(dir)
	assert_true(back != null)
	assert_eq(back.segments.size(), m.segments.size())
	assert_eq(back.nodes.size(), m.nodes.size())
