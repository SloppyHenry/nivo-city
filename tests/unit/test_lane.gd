extends "res://tests/test_case.gd"
## Tests rund um lane (zusammengelegt aus 2 Dateien).

# --- lane_coverage -------------------------------------------------
# Shipped map: every drawn car street has a drivable lane, and no lane
# ends in nowhere.

## A lane may be this far from the street center (m).
const REACH := 14.0
const SAMPLE := 5.0


func test_every_car_road_has_lanes_and_no_lane_ends() -> void:
	var plan := StreetPlanData.load_file(StreetBuilder.PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var net := LaneNet.build(graph, plan, null)
	for piece: LaneNet.Piece in net.pieces:
		assert_false(piece.next.is_empty(), "Stück ohne Nachfolger bei %s" % piece.points[0])
	var cells := _cells(net)
	for road: StreetPlanData.Poly in plan.roads:
		if not LaneNet.CAR_CLASSES.has(road.cls):
			continue
		var missed := 0
		var total := 0
		for j: int in road.points.size() - 1:
			var a := road.points[j]
			var b := road.points[j + 1]
			var n := maxi(1, ceili(a.distance_to(b) / SAMPLE))
			for k: int in n:
				var q := a.lerp(b, (k + 0.5) / n)
				if _in_plaza(plan, q):
					continue
				total += 1
				missed += int(not cells.has(Vector2i(floori(q.x / REACH), floori(q.z / REACH))))
		assert_true(missed * 5 <= total, "Straße ab %s ohne Spur" % road.points[0])


## Grid cells around all lane points.
static func _cells(net: LaneNet) -> Dictionary:
	var out := {}
	for piece: LaneNet.Piece in net.pieces:
		for p: Vector3 in piece.points:
			var c := Vector2i(floori(p.x / REACH), floori(p.z / REACH))
			for dx: int in range(-1, 2):
				for dz: int in range(-1, 2):
					out[c + Vector2i(dx, dz)] = true
	return out


## On squares the ring leads instead of the drawn straights.
static func _in_plaza(plan: StreetPlanData, q: Vector3) -> bool:
	for p: StreetPlanData.Plaza in plan.plazas:
		var d := Vector2(q.x - p.center.x, q.z - p.center.z)
		if p.rx > 0.0 and d.length() <= maxf(p.rx, p.ry) + REACH:
			return true
	return false


# --- lane_shift ----------------------------------------------------
# Lane change: neighbor lanes in the network, gap check.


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


## Cars use as many lanes per direction as are painted: one on the main road, in the middle
## of its half, two only on the boulevard with its dashed line between them.
func test_lanes_match_the_markings() -> void:
	var c := StreetGraph.Class
	for cls: int in LaneNet.CAR_CLASSES:
		assert_eq(LaneNet.LANES[cls], 2 if cls == c.BOULEVARD else 1, "Klasse %d" % cls)
	var points: Array[Vector3] = [Vector3(0, 0, 0), Vector3(100, 0, 0)]
	var graph := StreetGraph.build_from_polys([{"cls": c.MAIN, "points": points}])
	var net := LaneNet.build(graph, StreetPlanData.new(), null)
	var lanes := 0
	for p: LaneNet.Piece in net.pieces:
		if p.kind != LaneNet.Kind.LANE:
			continue
		lanes += 1
		assert_eq(p.side, -1, "keine Nachbarspur")
		assert_almost_eq(absf(p.points[0].z), 4.0, 0.01, "Mitte der Fahrbahnhälfte")
	assert_eq(lanes, 2, "eine Spur je Richtung")
