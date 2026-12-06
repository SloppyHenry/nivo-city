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
