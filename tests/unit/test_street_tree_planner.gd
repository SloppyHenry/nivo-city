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
