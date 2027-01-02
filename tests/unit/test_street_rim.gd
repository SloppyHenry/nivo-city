extends "res://tests/test_case.gd"
## The outer edge of a sidewalk runs down to the ground behind it ([StreetRim]), but not on
## bridges and next to squares.

const CLS := StreetGraph.Class.MAIN


static func _plan() -> StreetPlanData:
	var plan := StreetPlanData.new()
	var line := StreetPlanData.Poly.new()
	line.cls = CLS
	line.points = [Vector3.ZERO, Vector3(200.0, 0.0, 0.0)]
	plan.roads.append(line)
	return plan


static func _walk(plan: StreetPlanData) -> RoadHeight:
	var walk := StreetMesher.build(StreetGraph.build(plan), plan).sidewalk
	var road := RoadHeight.new()
	road.use_surfaces({"Gehweg": walk})
	return road


func test_only_the_outer_edge_goes_down() -> void:
	var road := _walk(_plan())
	var outer := StreetGraph.band_half(CLS)
	var top := StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
	for side: float in [-1.0, 1.0]:
		assert_almost_eq(road.height_at(100.0, side * (outer - 0.001)), 0.0, 0.01, "outer edge")
		assert_almost_eq(road.height_at(100.0, side * (outer - 1.01)), top, 0.001, "further in")


func test_level_next_to_a_square() -> void:
	var plan := _plan()
	var square := StreetPlanData.Plaza.new()
	square.center = Vector3(100.0, 0.0, 0.0)
	square.radius = 20.0
	plan.plazas.append(square)
	var road := _walk(plan)
	var z := StreetGraph.band_half(CLS) - 0.001
	var top := StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
	assert_almost_eq(road.height_at(100.0, z), top, 0.001, "at the square")
	assert_almost_eq(road.height_at(30.0, z), 0.0, 0.01, "further along")


func test_level_on_a_bridge() -> void:
	var plan := _plan()
	plan.roads[0].points = [Vector3(0.0, 6.0, 0.0), Vector3(200.0, 6.0, 0.0)]
	var road := _walk(plan)
	var top := 6.0 + StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
	assert_almost_eq(
		road.height_at(100.0, StreetGraph.band_half(CLS) - 0.001), top, 0.001, "bridge"
	)
