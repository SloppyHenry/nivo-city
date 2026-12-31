extends "res://tests/test_case.gd"
## Street trees: kinds, spacing between them, no duplicate spots.


func test_trees_line_the_streets() -> void:
	var plan := StreetPlanData.load_file(StreetBuilder.PLAN, GroundHeight.new())
	var trees := StreetTreePlanner.plan(StreetGraph.build(plan))
	assert_true(trees.size() > 100, "viele Straßenbäume")
	var allowed := StreetTreePlanner.TREES.duplicate()
	allowed.append(StreetTreePlanner.MEDIAN_BUSH)
	var seen := {}
	for t: GlbPlacement in trees:
		var key := "%s/%s" % [t.group, t.model]
		assert_true(allowed.has(key) or key == StreetTreePlanner.MEDIAN_TREE, key)
		assert_eq(t.area_name, StreetTreePlanner.AREA, "eigener Bereich")
		var at := t.transform.origin
		var cell := Vector2i(roundi(at.x), roundi(at.z))
		assert_false(seen.has(cell), "zwei Pflanzen an einer Stelle")
		seen[cell] = true


## Limes and bushes in the middle of a boulevard stand in its green strip, never on the asphalt.
func test_plants_of_the_boulevard_stand_in_its_green_strip() -> void:
	var plan := StreetPlanData.load_file(StreetBuilder.PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var cover := StreetCover.build(graph, plan)
	var middle: Array[String] = [StreetTreePlanner.MEDIAN_TREE, StreetTreePlanner.MEDIAN_BUSH]
	var seen := 0
	for t: GlbPlacement in StreetTreePlanner.plan(graph, null, cover):
		if not "%s/%s" % [t.group, t.model] in middle:
			continue
		seen += 1
		var at := t.transform.origin
		for turn: int in 8:
			var beside := Vector3(StreetCover.POST, 0.0, 0.0).rotated(Vector3.UP, turn * PI * 0.25)
			assert_false(cover.on_road(at + beside, 0.0), "on the asphalt at %s" % at)
	assert_true(seen > 50, "%d plants" % seen)


## No tree and no furniture piece stands in front of a door: they move or drop out.
func test_door_zones_stay_free() -> void:
	var plan := StreetPlanData.load_file(StreetBuilder.PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var free := StreetTreePlanner.plan(graph)
	var doors := DoorClearance.new()
	for t: GlbPlacement in free.slice(0, 200, 7):  # put a door right where a tree stands
		var o := t.transform.origin
		doors.add_zone(Vector2(o.x, o.z) + Vector2(0.0, -3.0), Vector2(0.0, 1.0), 1.6)
	assert_true(doors.count() > 10, "Testtüren")
	var trees := StreetTreePlanner.plan(graph, doors)
	assert_true(trees.size() > 100, "Bäume bleiben")
	for t: GlbPlacement in trees:
		assert_false(
			doors.blocks(t.transform.origin, StreetTreePlanner.DOOR_RADIUS), "Baum vor Tür"
		)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var empty: Array[Vector3] = []
	for f: StreetFurniturePlanner.FurnitureSpec in GraphFurniturePlanner.plan(
		graph, empty, rng, doors
	):
		assert_false(doors.blocks(f.position, GraphFurniturePlanner.DOOR_RADIUS), "Möbel vor Tür")


## Straight street along x at [param z], from height [param ya] to [param yb];
## [param stored]: with a profile of its own.
func _road(z: float, ya: float, yb: float, stored: bool) -> StreetPlanData.Poly:
	var r := StreetPlanData.Poly.new()
	r.cls = StreetGraph.Class.BOULEVARD
	r.points = [Vector3(0, ya, z), Vector3(100, (ya + yb) * 0.5, z), Vector3(200, yb, z)]
	r.fixed = stored
	return r


## Above 0, below 0, a street crossing over another one, and one that waits for the terrain.
func test_only_trees_on_stored_heights_are_marked() -> void:
	var plan := StreetPlanData.new()
	plan.roads = [
		_road(0.0, 4.0, 9.0, true),
		_road(100.0, -6.0, -2.0, true),
		_road(200.0, 0.0, 0.0, true),
		_road(300.0, 0.0, 0.0, false),
	]
	var polys: Array = []
	for r: StreetPlanData.Poly in plan.roads:
		polys.append({"cls": r.cls, "points": r.points})
	var trees := StreetTreePlanner.plan(
		StreetGraph.build_from_polys(polys), null, null, StoredHeights.of(plan)
	)
	var seen := {}
	for t: GlbPlacement in trees:
		var row := roundi(t.transform.origin.z / 100.0)
		seen[row] = true
		assert_eq(t.on_profile, row != 3, "street %d at %.1f" % [row, t.transform.origin.y])
	assert_eq(seen.size(), 4, "trees on every street")


func test_a_bridge_and_the_street_below_are_told_apart() -> void:
	var plan := StreetPlanData.new()
	plan.roads = [_road(0.0, 7.0, 7.0, true), _road(0.0, 0.0, 0.0, false)]
	var heights := StoredHeights.of(plan)
	assert_true(heights.at(Vector3(50, 7.0, 0)), "on the bridge")
	assert_false(heights.at(Vector3(50, 0.0, 0)), "below it")
	assert_false(StoredHeights.of(StreetPlanData.new()).at(Vector3.ZERO), "flat map")
