extends "res://tests/test_case.gd"
## Pedestrian graph: no walking link leads over a roadway ([GraphSidewalks], [RoadCover]).


func test_no_walking_link_leads_over_asphalt() -> void:
	var basis := PlanBasis.of(MapSource.LEGACY_PLAN)
	var layout := GraphTrafficLayout.build(basis.graph, basis.plan)
	var walks := GraphSidewalks.build(basis.graph, layout)
	var sg := walks.graph
	var roads := RoadCover.new(basis.graph)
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
