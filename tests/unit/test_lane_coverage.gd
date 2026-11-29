extends "res://tests/test_case.gd"
## Ausgelieferte Karte: Jede gezeichnete Autostraße hat eine befahrbare Spur, und keine Spur
## endet im Nichts.

## So weit darf eine Spur von der Straßenmitte liegen (m).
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


## Rasterzellen rund um alle Spurpunkte.
static func _cells(net: LaneNet) -> Dictionary:
	var out := {}
	for piece: LaneNet.Piece in net.pieces:
		for p: Vector3 in piece.points:
			var c := Vector2i(floori(p.x / REACH), floori(p.z / REACH))
			for dx: int in range(-1, 2):
				for dz: int in range(-1, 2):
					out[c + Vector2i(dx, dz)] = true
	return out


## Auf Plätzen führt der Ring statt der gezeichneten Geraden.
static func _in_plaza(plan: StreetPlanData, q: Vector3) -> bool:
	for p: StreetPlanData.Plaza in plan.plazas:
		var d := Vector2(q.x - p.center.x, q.z - p.center.z)
		if p.rx > 0.0 and d.length() <= maxf(p.rx, p.ry) + REACH:
			return true
	return false
