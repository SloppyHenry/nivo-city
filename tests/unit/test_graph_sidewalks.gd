extends "res://tests/test_case.gd"
## Pedestrian graph: no walking link leads over a roadway ([GraphSidewalks], [RoadCover]).


func test_no_walking_link_leads_over_asphalt() -> void:
	var basis := PlanBasis.of(MapSource.LEGACY_PLAN)
	var layout := GraphTrafficLayout.build(basis.graph, basis.plan)
	var walks := GraphSidewalks.build(basis.graph, layout)
	var sg := walks.graph
	var roads := walks.roads
	assert_true(not walks.crosswalks.is_empty(), "there are crossings")
	assert_eq(sg.heights.size(), sg.nodes.size())
	assert_eq(sg.room.size(), sg.nodes.size())
	var bad := 0
	for a: int in sg.nodes.size():
		for b: int in sg.neighbors[a]:
			if b > a and sg.crossing_between(a, b) < 0:
				var h := (sg.heights[a] + sg.heights[b]) * 0.5
				if roads.over(sg.nodes[a], sg.nodes[b], h) > 1.0:
					bad += 1
	assert_eq(bad, 0)


func test_people_get_to_the_industrial_east_on_foot() -> void:
	var basis := PlanBasis.of(MapSource.LEGACY_PLAN)
	var layout := GraphTrafficLayout.build(basis.graph, basis.plan)
	var sg := GraphSidewalks.build(basis.graph, layout).graph
	var town := sg.nearest_node(Vector2(380, 6))
	assert_true(_joined(sg, town, sg.nearest_node(Vector2(560, 6))), "along the south side")
	assert_true(_joined(sg, town, sg.nearest_node(Vector2(560, -6))), "along the north side")


func test_alleys_are_walked_along_the_houses() -> void:
	var lane := StreetGraph.Class.LANE
	var grid := StreetGraph.Class.GRID
	var street: Array[Vector3] = [Vector3(-60, 0, 0), Vector3(0, 0, 0), Vector3(60, 0, 0)]
	var alley: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0, 0, 80)]
	var g := StreetGraph.build_from_polys(
		[{"cls": grid, "points": street}, {"cls": lane, "points": alley}]
	)
	var walks := GraphSidewalks.build(g, TrafficLayout.new())
	var sg := walks.graph
	var west := sg.nearest_node(Vector2(-1.5, 50.0))
	var east := sg.nearest_node(Vector2(1.5, 50.0))
	assert_true(west != east, "one way along each side")
	assert_true(sg.nodes[west].x < -1.0 and sg.nodes[east].x > 1.0)
	assert_true(walks.roads.over(sg.nodes[west], sg.nodes[east], 0.0) > 0.8, "middle stays road")
	assert_true(not sg.neighbors[west].has(east))
	# The sidewalk passing the mouth goes on behind it.
	var from := sg.nearest_node(Vector2(-40.0, 6.0))
	var to := sg.nearest_node(Vector2(40.0, 6.0))
	assert_true(_joined(sg, from, to), "sidewalk goes on past the alley")
	var full := RoadCover.new(g)
	assert_true(full.on_road(Vector2(0.0, 40.0), 0.0) and full.on_road(Vector2(2.0, 40.0), 0.0))
	assert_true(not walks.roads.on_road(Vector2(2.0, 40.0), 0.0))


func test_ways_in_alleys_lead_around_a_house() -> void:
	var solids := SolidWorld.create()
	if solids == null:
		return
	var alley: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0, 0, 80)]
	var g := StreetGraph.build_from_polys([{"cls": StreetGraph.Class.LANE, "points": alley}])
	var half := StreetGraph.road_half(StreetGraph.Class.LANE)
	# A wall from the west front almost to the middle, then one across the whole alley.
	solids.add_line(PackedVector3Array([Vector3(-9, 0, 40), Vector3(-0.8, 0, 40)]), 3.0)
	var sg := GraphSidewalks.build(g, TrafficLayout.new(), solids).graph
	assert_true(_joined_west(sg, half), "around the house")
	for a: int in sg.nodes.size():
		for b: int in sg.neighbors[a]:
			var p := sg.nodes[a].lerp(sg.nodes[b], 0.5)
			assert_true(solids.free_spot(p, 0.0).distance_to(p) < 1.6, "free at %s" % p)
	solids.add_line(PackedVector3Array([Vector3(-9, 0, 40), Vector3(9, 0, 40)]), 3.0)
	sg = GraphSidewalks.build(g, TrafficLayout.new(), solids).graph
	assert_true(not _joined_west(sg, half), "no way through a wall")


func _joined_west(sg: SidewalkGraph, half: float) -> bool:
	var x := 0.7 - half
	return _joined(sg, sg.nearest_node(Vector2(x, 15.0)), sg.nearest_node(Vector2(x, 65.0)))


func _joined(sg: SidewalkGraph, from: int, to: int) -> bool:
	var seen := {from: true}
	var todo: Array[int] = [from]
	while not todo.is_empty():
		for nb: int in sg.neighbors[todo.pop_back()]:
			if not seen.has(nb):
				seen[nb] = true
				todo.append(nb)
	return seen.has(to)
