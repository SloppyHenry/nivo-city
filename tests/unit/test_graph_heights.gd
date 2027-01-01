extends "res://tests/test_case.gd"
## Heights of a finished street graph ([GraphHeights]): the same as if it were built anew, so
## saving a map (which stores the profiles) moves no street.


func _plan(heights: Array[float]) -> StreetPlanData:
	var road := StreetPlanData.Poly.new()
	road.cls = StreetPlanData.CLASS_NAMES["MAIN"]
	for i: int in heights.size():
		road.points.append(Vector3(200.0 * i / (heights.size() - 1), heights[i], 0.0))
	var out := StreetPlanData.new()
	out.half_extent = 500.0
	out.roads.append(road)
	return out


func test_crest_between_two_points_arrives_in_the_graph() -> void:
	var flat := StreetGraph.build(_plan([0.0, 0.0] as Array[float]))
	var hilly := _plan([1.0, 4.0, 6.0, 5.0, 2.0] as Array[float])
	var got := GraphHeights.patched(flat, hilly).edges[0].points
	assert_eq(got.size(), 5)
	for i: int in got.size():
		assert_almost_eq(got[i].distance_to(hilly.roads[0].points[i]), 0.0, 0.001)
	assert_eq(flat.edges[0].points.size(), 2, "the old graph stays as it was")


func test_same_as_after_saving() -> void:
	var hilly := _plan([1.0, 4.0, 6.0, 5.0, 2.0] as Array[float])
	var before := GraphHeights.patched(StreetGraph.build(_plan([0.0, 0.0] as Array[float])), hilly)
	var after := GraphHeights.patched(StreetGraph.build(hilly), hilly)
	assert_eq(before.edges[0].points, after.edges[0].points)


func test_flat_streets_get_no_points() -> void:
	var flat := _plan([0.0, 0.0] as Array[float])
	assert_eq(GraphHeights.patched(StreetGraph.build(flat), flat).edges[0].points.size(), 2)


func test_marked_stops_stay() -> void:
	var plan := _plan([0.0, 0.0] as Array[float])
	plan.stops.assign([{"art": "bus", "x": 100.0, "z": 0.0, "rot": 90.0}])
	assert_true(StreetStops.has_bus(GraphHeights.patched(StreetGraph.build(plan), plan)))
