extends "res://tests/test_case.gd"
## Street class PEDESTRIAN: a grid street without cars, paved from house to house.

const ZONE := StreetGraph.Class.PEDESTRIAN
const GRID := StreetGraph.Class.GRID


## A zone between two grid streets.
func _graph(middle: int) -> StreetGraph:
	var a: Array[Vector3] = [Vector3(0, 0, -80), Vector3(0, 0, 0), Vector3(0, 0, 80)]
	var b: Array[Vector3] = [Vector3(120, 0, -80), Vector3(120, 0, 0), Vector3(120, 0, 80)]
	var c: Array[Vector3] = [Vector3(0, 0, 0), Vector3(120, 0, 0)]
	return StreetGraph.build_from_polys(
		[{"cls": GRID, "points": a}, {"cls": GRID, "points": b}, {"cls": middle, "points": c}]
	)


func test_takes_the_room_of_a_grid_street() -> void:
	assert_eq(StreetGraph.road_half(ZONE), StreetGraph.road_half(GRID))
	assert_eq(StreetGraph.band_half(ZONE), StreetGraph.band_half(GRID))
	assert_true(StreetGraph.GRAPH_CLASSES.has(ZONE), "edge of a block")
	assert_eq(_graph(ZONE).edges.size(), _graph(GRID).edges.size(), "same graph")


func test_no_cars() -> void:
	assert_false(StreetGraph.CAR_CLASSES.has(ZONE))
	assert_false(LaneNet.CAR_CLASSES.has(ZONE))


func test_paved_without_lines() -> void:
	var plan := StreetPlanData.new()
	var zone := StreetMesher.build(_graph(ZONE), plan)
	var street := StreetMesher.build(_graph(GRID), plan)
	assert_true(zone.asphalt.tris < street.asphalt.tris, "less asphalt")
	assert_true(zone.sidewalk.tris > street.sidewalk.tris, "more paving")
	assert_true(
		(
			StreetMarkings.build(_graph(ZONE), plan).white.tris
			< StreetMarkings.build(_graph(GRID), plan).white.tris
		),
		"no centre line"
	)


func test_offered_in_the_map_editor() -> void:
	var offered := RoadRules.TYPES.any(func(t: Array) -> bool: return t[0] == "PEDESTRIAN")
	assert_true(offered, "in the street dock")
	assert_eq(StreetPlanData.CLASS_NAMES["PEDESTRIAN"], ZONE)


## Maps keep their twelve stored grade limits; the new class has its default.
func test_grade_limits_stay_readable() -> void:
	var stored: Array[float] = StreetGrades.MAX_GRADE.slice(0, StreetGrades.STORED)
	stored[GRID] = 0.2
	var all := StreetGrades.filled(stored)
	assert_eq(all.size(), StreetGraph.Class.size())
	assert_eq(all[GRID], 0.2, "own limit of the map")
	assert_eq(all[ZONE], StreetGrades.MAX_GRADE[ZONE])
