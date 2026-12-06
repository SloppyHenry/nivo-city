extends "res://tests/test_case.gd"
## Lane change: neighbor lanes in the network, gap check.


func test_free_window() -> void:
	var taken := PackedFloat32Array([50.0])
	assert_false(LaneShift.is_free(taken, 45.0), "Auto 5 m voraus")
	assert_false(LaneShift.is_free(taken, 58.0), "Auto 8 m dahinter")
	assert_true(LaneShift.is_free(taken, 30.0), "weit genug dahinter")
	assert_true(LaneShift.is_free(taken, 65.0), "weit genug davor")


func test_two_lane_roads_know_their_side() -> void:
	var plan := StreetPlanData.load_file(StreetBuilder.PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var net := LaneNet.build(graph, plan, null)
	var pairs := 0
	for i: int in net.pieces.size():
		var p := net.pieces[i]
		if p.side < 0:
			continue
		pairs += 1
		var o := net.pieces[p.side]
		assert_eq(o.side, i, "gegenseitig")
		assert_eq(o.edge, p.edge, "gleiche Kante")
		assert_true(o.lane != p.lane, "andere Spur")
		assert_true(
			net.heading_at(i, 0.0).dot(net.heading_at(p.side, 0.0)) > 0.9, "gleiche Richtung"
		)
	assert_true(pairs > 0, "es gibt zweispurige Straßen")
