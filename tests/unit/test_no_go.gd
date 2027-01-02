extends "res://tests/test_case.gd"
## No-go areas: streets and sidewalks through one get neither lanes nor footways.


func test_lanes_and_sidewalks_keep_out() -> void:
	var plan := StreetPlanData.new()
	plan.roads.append(_road("West", Vector3(0, 0, 0), Vector3(100, 0, 0)))
	plan.roads.append(_road("East", Vector3(100, 0, 0), Vector3(200, 0, 0)))
	plan.roads.append(_road("Side", Vector3(100, 0, 0), Vector3(100, 0, 100)))
	var graph := StreetGraph.build(plan)
	var layout := GraphTrafficLayout.build(graph, plan)
	var zone := PackedVector2Array(
		[Vector2(140, -30), Vector2(160, -30), Vector2(160, 30), Vector2(140, 30)]
	)
	var areas: Array[PackedVector2Array] = [zone]
	var walks := GraphSidewalks.build(graph, layout)
	walks.no_go = areas
	var open_nodes := walks.graph.nodes.size()
	walks.graph.keep_off(areas)
	assert_true(walks.graph.nodes.size() < open_nodes, "sidewalk nodes dropped")
	for a: int in walks.graph.nodes.size():
		for b: int in walks.graph.neighbors[a]:
			var line := PackedVector2Array([walks.graph.nodes[a], walks.graph.nodes[b]])
			assert_false(NoGo.crosses(line, areas), "no footway through the area")
	var free := LaneNet.build(graph, plan, layout)
	var net := walks.lane_net(graph, plan, layout)
	assert_false(net.pieces.is_empty(), "the other streets keep their lanes")
	assert_true(net.pieces.size() < free.pieces.size(), "lanes of the closed street left out")
	for p: LaneNet.Piece in net.pieces:
		var line := PackedVector2Array()
		for at: Vector3 in p.points:
			line.append(Vector2(at.x, at.z))
		assert_false(NoGo.crosses(line, areas), "no lane through the area")
		assert_false(p.next.is_empty(), "every lane leads on")


static func _road(name: String, a: Vector3, b: Vector3) -> StreetPlanData.Poly:
	var road := StreetPlanData.Poly.new()
	road.name = name
	road.cls = StreetGraph.Class.MAIN
	road.points = [a, b]
	return road
