extends "res://tests/test_case.gd"
## Gleichheit: Neontal aus der Karte (B1) = Neontal aus Plan + Overrides (alter Pfad).

const PLAN := MapSource.LEGACY_PLAN
## Stand B1 (1:1 aus den alten Dateien); die ausgelieferte Karte ist seit B7 v2.
const BASE_DIR := "res://tools/dev/data/neontal_v1"


func after_each() -> void:
	MapSource.enabled = true
	MapSource.active_dir = ""
	MapSource.reset()


func _legacy() -> StreetPlanData:
	return StreetPlanData.load_legacy(PLAN, GroundHeight.new(), true)


func _from_map() -> StreetPlanData:
	MapSource.enabled = true
	MapSource.active_dir = BASE_DIR
	MapSource.reset()
	return StreetPlanData.load_file(PLAN, GroundHeight.new())


func _length(list: Array[StreetPlanData.Poly]) -> float:
	var sum := 0.0
	for p: StreetPlanData.Poly in list:
		sum += StreetMesher.path_length(p.points)
	return sum


func _points(list: Array[StreetPlanData.Poly]) -> int:
	var n := 0
	for p: StreetPlanData.Poly in list:
		n += p.points.size()
	return n


func test_shipped_map_loads_and_is_valid() -> void:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	assert_true(m != null, str(MapStore.last_errors))
	assert_eq(m.map_name, "Neontal")
	assert_true(m.size.x > 2500.0 and m.size.y > 1500.0)


func test_game_uses_map() -> void:
	MapSource.enabled = true
	MapSource.reset()
	assert_true(MapSource.map_for(PLAN) != null)
	MapSource.enabled = false
	assert_true(MapSource.map_for(PLAN) == null)


func test_plan_counts_and_length_equal() -> void:
	var a := _legacy()
	var b := _from_map()
	assert_eq(b.roads.size(), a.roads.size())
	assert_eq(b.tracks.size(), a.tracks.size())
	assert_eq(b.bridges.size(), a.bridges.size())
	assert_eq(b.plazas.size(), a.plazas.size())
	assert_eq(b.areas.size(), a.areas.size())
	assert_eq(b.gates.size(), a.gates.size())
	assert_eq(b.cul_de_sacs.size(), a.cul_de_sacs.size())
	assert_eq(_points(b.roads), _points(a.roads))
	assert_almost_eq(_length(b.roads), _length(a.roads), 0.5)
	assert_almost_eq(_length(b.tracks), _length(a.tracks), 0.5)
	assert_eq(b.canal_rect, a.canal_rect)
	assert_eq(b.half_extent, a.half_extent)


func test_graph_equal() -> void:
	var ga := StreetGraph.build(_legacy())
	var gb := StreetGraph.build(_from_map())
	assert_eq(gb.nodes.size(), ga.nodes.size())
	assert_eq(gb.edges.size(), ga.edges.size())
	var la := 0.0
	var lb := 0.0
	for e: StreetGraph.Edge in ga.edges:
		la += StreetMesher.path_length(e.points)
	for e: StreetGraph.Edge in gb.edges:
		lb += StreetMesher.path_length(e.points)
	assert_almost_eq(lb, la, 1.0)


func test_building_count_equal() -> void:
	MapSource.enabled = false
	var legacy := CityBuildings.plan_all(PLAN, true, true)
	MapSource.enabled = true
	MapSource.active_dir = BASE_DIR
	MapSource.reset()
	var mapped := CityBuildings.plan_all(PLAN, true, true)
	assert_true(legacy.size() > 500, "Neontal hat Häuser: %d" % legacy.size())
	assert_eq(mapped.size(), legacy.size())


func test_editor_data_in_map_equals_files() -> void:
	var m := MapStore.load_map(MapSource.NEONTAL_DIR)
	var placed := BuildingOverrides.load_entries(BuildingOverrides.path_for(PLAN))
	var removed := BuildingOverrides.load_removed(BuildingOverrides.path_for(PLAN))
	var green := GreeneryData.load_file(GreeneryData.path_for(PLAN))
	assert_eq(m.buildings_placed.size(), placed.size())
	assert_eq(m.buildings_removed.size(), removed.size())
	assert_eq(m.greenery_objects.size(), green["objects"].size())
	assert_eq(m.greenery_areas.size(), green["areas"].size())
	assert_eq(m.building_seed, CityBuildings.SEED)
