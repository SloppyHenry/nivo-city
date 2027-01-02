extends "res://tests/test_case.gd"
## Neontal v2: terrain underlaid, grades kept, "ready to play?" without defects,
## edges shortened, cache key follows the map; plus dead-end detection.

const TEST_DIR := "user://karten_test/b7_test"


func after_each() -> void:
	MapSource.active_dir = ""
	MapSource.reset()
	for f: String in ["karte.json"]:
		DirAccess.remove_absolute(TEST_DIR.path_join(f))
	DirAccess.remove_absolute(TEST_DIR)
	TestTmp.clean()


func _map() -> MapData:
	return MapStore.load_map(MapSource.NEONTAL_DIR)


func test_v2_has_terrain_and_flat_core() -> void:
	var m := _map()
	assert_true(m != null, str(MapStore.last_errors))
	assert_eq(m.version, 3, "Bootsliegeplätze")
	var f := TerrainCodec.decode(m.terrain)
	assert_true(f != null, "Gelände lesbar")
	assert_almost_eq(f.height_at(0.0, 0.0), 0.0, 0.001, "Kern eben")
	assert_almost_eq(f.height_at(300.0, -300.0), 0.0, 0.001, "Kern eben")
	var mountain := Vector2(214, 1280)  # the observatory stands on it
	var top := 0.0
	var hills := 0.0
	for i: int in f.heights.size():
		var at := f.origin + Vector2(i % f.cols, i / f.cols) * f.cell
		top = maxf(top, f.heights[i])
		if at.distance_to(mountain) > 200.0:
			hills = maxf(hills, f.heights[i])
	assert_true(hills > 5.0 and hills < 30.0, "sanfte Hügel, höchster Punkt %.1f m" % hills)
	assert_true(top > 55.0 and top < 65.0, "Berg der Sternwarte, höchster Punkt %.1f m" % top)


func test_roads_respect_grade_limits() -> void:
	var m := _map()
	var f := TerrainCodec.decode(m.terrain)
	var plan := MapPlan.to_plan(m, GroundHeight.new())
	var follow := TerrainFollow.new()
	follow.set_field(f)
	follow.apply(plan)
	var limits: Array[float] = StreetGrades.MAX_GRADE
	assert_eq(StreetGrades.plan_violations(plan, limits).size(), 0, "keine zu steile Straße")


func test_ready_check_is_clean() -> void:
	# Of the 3000 generated houses, 2 towers are placed by hand, 14 made way for the Broadway
	# and 17 for Chinatown. The budget may be called tight, but has to hold.
	var found := MapCheck.run(_map(), 2967)
	var texts: Array[String] = []
	for e: Dictionary in found:
		if e["id"] != &"budget" or e["severity"] != &"hinweis":
			texts.append(str(e["text"]))
	assert_true(texts.is_empty(), "Spielbereit: %s" % [texts])


func test_tails_are_trimmed() -> void:
	var m := _map()
	for n: Dictionary in m.nodes:
		assert_true(
			absf(float(n["x"])) < 2300.0 and absf(float(n["z"])) < 1600.0, "Knoten %s" % [n]
		)
	assert_true(m.bounds.size.x < 3300.0 and m.bounds.size.y < 2300.0, "Karte ist kompakt")


func test_cache_key_follows_map_file() -> void:
	var m := _map()
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	assert_true(MapStore.save_map(m, TEST_DIR))
	MapSource.active_dir = TEST_DIR
	var k1 := PlanCache.key_for(CityBuildings.PLAN)
	m.start_seed += 1
	assert_true(MapStore.save_map(m, TEST_DIR))
	var k2 := PlanCache.key_for(CityBuildings.PLAN)
	assert_true(k1 != k2, "geänderte Karte = anderer Cache-Schlüssel")


func _line_map() -> MapData:
	var m := MapData.new()
	m.nodes = [
		{"id": 1, "x": 0.0, "z": 0.0, "y": 0.0},
		{"id": 2, "x": 100.0, "z": 0.0, "y": 0.0},
		{"id": 3, "x": 50.0, "z": 0.0, "y": 0.0},
		{"id": 4, "x": 50.0, "z": 100.0, "y": 0.0},
	]
	m.segments = [_seg(1, 1, 2), _seg(2, 3, 4)]
	return m


func _seg(id: int, a: int, b: int) -> Dictionary:
	return {"id": id, "a": a, "b": b, "class": "GRID", "kind": "strasse", "name": "", "points": []}


func test_t_junction_is_no_dead_end() -> void:
	var m := _line_map()
	var found := MapDeadEnds.find(m, MapGeometry.node_index(m))
	assert_eq(found.size(), 3, "nur die Enden bei 1, 2 und 4 sind Sackgassen")
	m.cul_de_sacs = [{"x": 50.0, "z": 100.0, "radius": 11.0}]
	assert_eq(MapDeadEnds.find(m, MapGeometry.node_index(m)).size(), 2, "Wendehammer löst es")


func test_plaza_end_is_no_dead_end() -> void:
	var m := _line_map()
	m.plazas = [{"name": "P", "x": 50.0, "z": 100.0, "kind": "rund", "radius": 18.0}]
	assert_eq(MapDeadEnds.find(m, MapGeometry.node_index(m)).size(), 2)
	assert_true(MapPlazaLinks.index_at(m, Vector2(50.0, 110.0)) == 0)
	assert_true(MapPlazaLinks.index_at(m, Vector2(50.0, 200.0)) == -1)
