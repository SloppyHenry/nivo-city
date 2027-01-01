extends "res://tests/test_case.gd"
## Neontal from the shipped map `resources/karten/neontal/karte.json`: plan, graph and
## buildings are created entirely from the map (the old `street_plan.*.json` aren't read).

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


## Two branches may hand out the same new number; a text merge does not notice.
func test_numbers_are_unique_and_streets_end_at_nodes() -> void:
	var file := FileAccess.get_file_as_string(MapSource.NEONTAL_DIR.path_join("karte.json"))
	var raw: Dictionary = JSON.parse_string(file)
	var nodes := {}
	for n: Dictionary in raw["knoten"]:
		assert_false(nodes.has(int(n["id"])), "Knoten %d doppelt" % int(n["id"]))
		nodes[int(n["id"])] = true
	var streets := {}
	for s: Dictionary in raw["segmente"]:
		var id := int(s["id"])
		assert_false(streets.has(id), "Segment %d doppelt" % id)
		streets[id] = true
		for end: String in ["a", "b"]:
			assert_true(nodes.has(int(s[end])), "Segment %d: Knoten %d fehlt" % [id, int(s[end])])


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


## Kölner Dom at the head of the U street next to the main station: the U is in the
## graph and joined to the Gartenallee at both legs, the Dom is a placed building.
func test_dom_u_street() -> void:
	var graph := StreetGraph.build(_plan())
	var corners: Array[Vector2] = [
		Vector2(308, 465), Vector2(200, 465), Vector2(200, 545), Vector2(308, 545)
	]
	var degrees: Array[int] = []
	for c: Vector2 in corners:
		var best := -1
		for n: int in graph.nodes.size():
			var p := Vector2(graph.nodes[n].x, graph.nodes[n].z)
			if p.distance_to(c) < 3.0:
				best = n
		assert_true(best >= 0, "kein Knoten bei %s" % c)
		degrees.append(graph.degree_of(best) if best >= 0 else 0)
	assert_eq(degrees, [3, 2, 2, 3] as Array[int])
	var dom := MapSource.placed_buildings(PLAN).filter(
		func(e: Dictionary) -> bool: return e["key"] == "koeln_kirchen/koelner_dom"
	)
	assert_eq(dom.size(), 1)


## The road to Industrie Ost starts at the eastern edge road: one junction with four arms.
func test_road_to_the_industrial_east_meets_the_edge_road() -> void:
	var graph := StreetGraph.build(_plan())
	var degrees: Array[int] = []
	for n: int in graph.nodes.size():
		if Vector2(graph.nodes[n].x, graph.nodes[n].z).distance_to(Vector2(451, 0)) < 5.0:
			degrees.append(graph.degree_of(n))
	assert_eq(degrees, [4] as Array[int])


## The plot of the concert arena is level at 0 m and nothing is planned on it.
func test_the_arena_plot_is_level_and_kept_free() -> void:
	var plot := Rect2(459.5, -330.0, 170.0, 132.0)
	var ground := TerrainCodec.decode(_map().terrain)
	for x: int in 35:
		for z: int in 28:
			var p := plot.position + Vector2(x, z) * 4.8
			assert_almost_eq(ground.height_at(p.x, p.y), 0.0, 0.0001)
	assert_eq(MapPlaces.blocked_on(PLAN).size(), 2)  # the arena and the power plant
	var plan := CityPlan.plan_fresh(PLAN)
	for p: GlbPlacement in plan.placements + plan.kit:
		var at := Vector2(p.transform.origin.x, p.transform.origin.z)
		assert_false(plot.has_point(at), "%s/%s" % [p.group, p.model])


## The delivery road behind the arena leaves Schlotweg at a junction with three arms. As a
## lane it has no traffic and nobody parks there.
func test_the_delivery_road_of_the_arena_meets_schlotweg() -> void:
	var graph := StreetGraph.build(_plan())
	var degrees: Array[int] = []
	for n: int in graph.nodes.size():
		if Vector2(graph.nodes[n].x, graph.nodes[n].z).distance_to(Vector2(694.4, -264)) < 5.0:
			degrees.append(graph.degree_of(n))
	assert_eq(degrees, [3] as Array[int])
	var lanes := _plan().roads.filter(
		func(r: StreetPlanData.Poly) -> bool: return r.name == "Lieferhof"
	)
	assert_eq(lanes.size(), 1)
	assert_eq(lanes[0].cls, StreetGraph.Class.LANE)


## Two towers reached the roadway with pillars and upper floors 1.75 m in front of their planned
## footprint; others stand in their places.
func test_towers_with_deep_fronts_stay_off_the_roadway() -> void:
	var cover := StreetCover.build(StreetGraph.build(_plan()), _plan())
	var seen := 0
	for p: GlbPlacement in CityBuildings.plan_all(PLAN):
		if p.group != "hochhaeuser" or not p.model in ["artdeco", "mt_stufe"]:
			continue
		seen += 1
		var box := BuildingAssets.aabb(p.group + "/" + p.model)
		var whole := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		var outline := BuildingOverrides.footprint_of(p.transform, whole)
		var on_road := cover.overlap(StreetCover.Layer.ROAD, outline, StreetCover.ANY_HEIGHT)
		assert_true(on_road < 0.5, "%s at %s: %.1f m²" % [p.model, p.transform.origin, on_road])
	assert_true(seen > 3, "%d such towers" % seen)


## The observatory stands on the levelled top of the southern hill, its path starts at a junction
## of the forest path and nothing else is planned on the plot.
func test_the_observatory_stands_level_at_the_end_of_its_path() -> void:
	var at := Vector2(214, 1238)
	var ground := TerrainCodec.decode(_map().terrain)
	for x: int in range(-17, 18, 2):
		for z: int in range(-11, 13, 2):
			assert_almost_eq(ground.height_at(at.x + x, at.y + z), 15.0, 0.001)
	var file := FileAccess.get_file_as_string(MapSource.NEONTAL_DIR.path_join("karte.json"))
	var raw: Dictionary = JSON.parse_string(file)
	var ends := {}
	for n: Dictionary in raw["knoten"]:
		var p := Vector2(n["x"], n["z"])
		if p in [Vector2(200, 1300), Vector2(214, 1250)]:
			var id := int(n["id"])
			ends[p] = raw["segmente"].reduce(
				func(sum: int, s: Dictionary) -> int:
					return sum + int(int(s["a"]) == id) + int(int(s["b"]) == id),
				0
			)
	assert_eq(ends, {Vector2(200, 1300): 3, Vector2(214, 1250): 1})
	var near: Array[String] = []
	for p: GlbPlacement in CityBuildings.plan_all(PLAN):
		if Vector2(p.transform.origin.x, p.transform.origin.z).distance_to(at) < 30.0:
			near.append(p.group + "/" + p.model)
	assert_eq(near, [Observatory.KEY] as Array[String])
