extends "res://tests/test_case.gd"
## Tests für den Straßengraphen RoadGraph (KI-Auto-Fahrgraph).

## Toleranz für Positionen und Kurvenlängen.
const EPS: float = 0.01
## Spurmitte bei road_half_width 4.0 und LANE_FRACTION 0.5.
const LANE: float = 2.0
## Haltlinien-Abstand bei road_half_width 4.0 und stop_gap 3.0.
const STOP: float = 7.0
## Kreuzungen je Achse im Standardraster.
const N: int = 3
## Index der mittleren Kreuzung des 3x3-Rasters.
const CENTER: int = 4
## Unterhalb der Mindestlänge kann keine Kurve sein.
const MIN_CURVE: float = 7.0
## Oberhalb der Maximallänge kann keine Kurve sein.
const MAX_CURVE: float = 25.0


## Der Fahrgraph zum Standard-Stadtnetz.
func _graph() -> RoadGraph:
	return RoadGraph.build(RoadNetwork.build(CityConfig.new()))


## Eckkreuzungen haben 2 Nachbarn, eine innere Kreuzung hat 4.
func test_corner_and_center_neighbors() -> void:
	var g := _graph()
	var corner := 0
	var inner := 0
	for i: int in g.size * g.size:
		var count := 0
		for d: int in RoadGraph.DIRS.size():
			if g.neighbor(i, d) != RoadGraph.NO_NEIGHBOR:
				count += 1
		if i == 0:
			corner = count
		elif i == CENTER:
			inner = count
	assert_eq(corner, 2, "Kreuzung 0 hat genau 2 Nachbarn")
	assert_eq(inner, 4, "Mitte 4 hat genau 4 Nachbarn")
	assert_eq(g.neighbor(0, 1), RoadGraph.NO_NEIGHBOR, "Ecke 0 hat keinen -z-Nachbarn")


## choices enthält alle Richtungen mit Nachbar außer der Gegenrichtung.
func test_choices_exclude_reverse() -> void:
	var g := _graph()
	var out: Array[int] = g.choices(CENTER, 0)
	assert_true(out.has(0), "Geradeaus ist erlaubt")
	assert_true(out.has(2), "rechts ist erlaubt")
	assert_true(out.has(3), "links ist erlaubt")
	assert_false(out.has(1), "Gegenrichtung von 0 ist ausgeschlossen")
	assert_eq(g.choices(0, 1), [2], "Ecke 0 bei Ankunft aus -z: nur +x")


## Die Ampel-IDs stimmen mit den Fahrzeugampeln von TrafficLayout überein.
func test_approach_ids_match_traffic_layout() -> void:
	var net := RoadNetwork.build(CityConfig.new())
	var g := RoadGraph.build(net)
	var layout := TrafficLayout.build(net)
	for i: int in net.intersections.size():
		for d: int in RoadGraph.DIRS.size():
			var aid := RoadGraph.approach_id(i, d)
			assert_eq(layout.vehicle_intersections[aid], i, "Ampel gehört zu Kreuzung i")
			var want := Vector3(RoadGraph.dir_vec(d).x, 0.0, RoadGraph.dir_vec(d).y)
			assert_true(layout.vehicle_dirs[aid].is_equal_approx(want), "Ampel-Richtung passt")


## Die Überweg-Mittelpunkte liegen vor und hinter der Kreuzung.
func test_crosswalk_indices() -> void:
	var net := RoadNetwork.build(CityConfig.new())
	var g := RoadGraph.build(net)
	var off := net.config.crosswalk_offset()
	for i: int in net.intersections.size():
		for d: int in RoadGraph.DIRS.size():
			var dir := RoadGraph.dir_vec(d)
			var c := g.center(i)
			var incoming := net.crosswalks[RoadGraph.crosswalk_in(i, d)].get_center()
			assert_true(incoming.distance_to(c - dir * off) < EPS, "Überweg vor Kreuzung")
			var outgoing := net.crosswalks[RoadGraph.crosswalk_out(i, d)].get_center()
			assert_true(outgoing.distance_to(c + dir * off) < EPS, "Überweg nach Kreuzung")


## Die Spur liegt rechts: bei +z auf -x, bei +x auf +z.
func test_lane_point_is_right_hand() -> void:
	var g := _graph()
	var mid := g.center(CENTER)
	var along_z: Vector2 = g.lane_point(CENTER, 0, 0.0)
	assert_almost_eq(along_z.x, mid.x - LANE, EPS, "rechts von +z ist -x")
	var along_x: Vector2 = g.lane_point(CENTER, 2, 0.0)
	assert_almost_eq(along_x.y, mid.y + LANE, EPS, "rechts von +x ist +z")


## Geradeaus: c ist der Mittelpunkt; Rechtsabbiegen: Kurve nach -x.
func test_turn_points() -> void:
	var g := _graph()
	var mid := g.center(CENTER)
	var straight := g.turn_points(CENTER, 0, 0)
	var middle := (straight[0] + straight[2]) * 0.5
	assert_true(straight[1].distance_to(middle) < EPS, "Geradeaus: c ist Mittelpunkt")
	var right := g.turn_points(CENTER, 0, 3)
	assert_almost_eq(right[0].x, mid.x - LANE, EPS, "p0 liegt seitlich der Spur")
	assert_almost_eq(right[0].y, mid.y - STOP, EPS, "p0 liegt vor der Kreuzung")
	assert_almost_eq(right[2].x, mid.x - STOP, EPS, "p2 liegt seitlich der Ausfahrt")
	assert_almost_eq(right[2].y, mid.y - LANE, EPS, "p2 liegt nach der Kreuzung")
	assert_almost_eq(right[1].x, mid.x - LANE, EPS, "c liegt seitlich der Einfahrt")
	assert_almost_eq(right[1].y, mid.y - LANE, EPS, "c liegt vor der Kreuzung")


## Geradeaus hat 14 m Länge; Rechtskurve kürzer als Linkskurve.
func test_turn_length_ordering() -> void:
	var g := _graph()
	assert_almost_eq(g.turn_length(CENTER, 0, 0), 2.0 * STOP, EPS, "Geradeaus 14")
	var right_len := g.turn_length(CENTER, 0, 3)
	var left_len := g.turn_length(CENTER, 0, 2)
	assert_true(right_len < left_len, "Rechtskurve ist kürzer als Linkskurve")
	assert_true(right_len > MIN_CURVE and right_len < MAX_CURVE, "Rechtskurve im Rahmen")
	assert_true(left_len > MIN_CURVE and left_len < MAX_CURVE, "Linkskurve im Rahmen")


## Die Bézierkurve startet bei p0 und endet bei p2.
func test_bezier_endpoints() -> void:
	var p0 := Vector2(1.0, 2.0)
	var c := Vector2(7.0, 8.0)
	var p2 := Vector2(11.0, 13.0)
	assert_true(RoadGraph.bezier(p0, c, p2, 0.0).is_equal_approx(p0), "Start bei t = 0")
	assert_true(RoadGraph.bezier(p0, c, p2, 1.0).is_equal_approx(p2), "Ende bei t = 1")


## Zwischen den Kreuzungen bleibt block_spacing - 2 * stop_offset übrig.
func test_segment_travel() -> void:
	var g := _graph()
	var city := CityConfig.new()
	assert_almost_eq(
		g.segment_travel(0), city.block_spacing - 2.0 * STOP, EPS, "Abschnitt 30 m"
	)
