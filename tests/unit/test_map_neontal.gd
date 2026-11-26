extends "res://tests/test_case.gd"
## Neontal aus der ausgelieferten Karte `resources/karten/neontal/karte.json`: Plan, Graph und
## Gebäude entstehen vollständig aus der Karte (die alten `street_plan.*.json` werden nicht gelesen).

const PLAN := MapSource.LEGACY_PLAN


func before_each() -> void:
	MapSource.enabled = true
	MapSource.active_dir = ""
	MapSource.reset()


func after_each() -> void:
	MapSource.enabled = true
	MapSource.active_dir = ""
	MapSource.reset()


func _map() -> MapData:
	return MapStore.load_map(MapSource.NEONTAL_DIR)


func _plan() -> StreetPlanData:
	return StreetPlanData.load_file(PLAN, GroundHeight.new())


func test_shipped_map_loads_and_is_valid() -> void:
	var m := _map()
	assert_true(m != null, str(MapStore.last_errors))
	assert_eq(m.map_name, "Neontal")
	assert_true(m.size.x > 2500.0 and m.size.y > 1500.0)


func test_game_uses_map() -> void:
	assert_true(MapSource.map_for(PLAN) != null)
	MapSource.enabled = false
	assert_true(MapSource.map_for(PLAN) == null)


func test_plan_matches_map() -> void:
	var m := _map()
	var plan := _plan()
	var kinds := {"gleis": 0, "bruecke": 0}
	for s: Dictionary in m.segments:
		if kinds.has(s["kind"]):
			kinds[s["kind"]] += 1
	assert_eq(plan.tracks.size(), kinds["gleis"])
	assert_eq(plan.bridges.size(), kinds["bruecke"])
	assert_eq(plan.roads.size(), m.segments.size() - kinds["gleis"] - kinds["bruecke"])
	assert_eq(plan.plazas.size(), m.plazas.size())
	assert_eq(plan.areas.size(), m.areas.size())
	assert_eq(plan.gates.size(), m.gates.size())
	assert_eq(plan.cul_de_sacs.size(), m.cul_de_sacs.size())
	assert_almost_eq(plan.half_extent, m.half_extent, 0.001)


func test_graph_builds() -> void:
	var graph := StreetGraph.build(_plan())
	assert_true(graph.nodes.size() > 200, "Knoten: %d" % graph.nodes.size())
	assert_true(graph.edges.size() > 300, "Kanten: %d" % graph.edges.size())


func test_buildings_from_map() -> void:
	var houses := CityBuildings.plan_all(PLAN, true, true)
	assert_true(houses.size() > 500, "Neontal hat Häuser: %d" % houses.size())


func test_editor_data_from_map() -> void:
	var m := _map()
	assert_eq(MapSource.placed_buildings(PLAN).size(), m.buildings_placed.size())
	assert_eq(MapSource.removed_buildings(PLAN).size(), m.buildings_removed.size())
	var green: Dictionary = MapSource.greenery(PLAN)
	assert_eq((green["objects"] as Array).size(), m.greenery_objects.size())
	assert_eq((green["areas"] as Array).size(), m.greenery_areas.size())
	assert_eq(m.building_seed, CityBuildings.SEED)
