class_name BridgeDecks
extends RefCounted
## Marked bridges from `plan.bridges` (e.g. the Broadway bridge): roadway plus
## fascia, railing and neon strip – even if the bridge is flat.

## Class of the bridge street (the Broadway bridge is a main street).
const CLS := StreetGraph.Class.MAIN
## The railing may reach this far (m) into the edge of another street.
const TOUCH := 0.5


## Adds roadway strips to [asphalt] and railings to [deck]/[glow].
static func add_all(
	plan: StreetPlanData,
	ground: GroundHeight,
	asphalt: StreetMesher.Surface,
	deck: StreetMesher.Surface,
	glow: StreetMesher.Surface
) -> void:
	var half := StreetGraph.band_half(CLS)
	for poly: StreetPlanData.Poly in plan.bridges:
		_road(asphalt, poly.points, half)
		BridgeMesher.add_marked(deck, glow, poly.points, half, ground, rails(plan, poly))


## Stations (from, to) between which [param bridge] has railings: a street it ends at stays free.
static func rails(plan: StreetPlanData, bridge: StreetPlanData.Poly) -> Vector2:
	var length := StreetMesher.path_length(bridge.points)
	var out := Vector2(0.0, length)
	while out.x < length and _on_street(plan, StreetMesher.point_at(bridge.points, out.x)):
		out.x += 1.0
	while out.y > out.x and _on_street(plan, StreetMesher.point_at(bridge.points, out.y)):
		out.y -= 1.0
	return out


## Whether an edge of the bridge at [param at] lies on another street of the plan.
static func _on_street(plan: StreetPlanData, at: Array) -> bool:
	for side: float in [-1.0, 1.0]:
		var edge := BridgeMesher.edge_point(at, StreetGraph.band_half(CLS) * side)
		var p := Vector2(edge.x, edge.z)
		for road: StreetPlanData.Poly in plan.roads:
			var near := StreetGraph.band_half(maxi(road.cls, 0)) - TOUCH
			for i: int in road.points.size() - 1:
				var a := Vector2(road.points[i].x, road.points[i].z)
				var b := Vector2(road.points[i + 1].x, road.points[i + 1].z)
				if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < near:
					return true
	return false


static func _road(asphalt: StreetMesher.Surface, pts: Array[Vector3], half: float) -> void:
	var length := StreetMesher.path_length(pts)
	var prev: Array = []
	var s := 0.0
	while s <= length + 0.01:
		var at := StreetMesher.point_at(pts, minf(s, length))
		if not prev.is_empty():
			var lift := Vector3.UP * (StreetMesher.Y_OFFSET + 0.02)
			var pa := BridgeMesher.edge_point(prev, half) + lift
			var pb := BridgeMesher.edge_point(at, half) + lift
			var qa := BridgeMesher.edge_point(prev, -half) + lift
			var qb := BridgeMesher.edge_point(at, -half) + lift
			asphalt.add_quad(qa, qb, pb, pa)
		prev = at
		s += BridgeMesher.STEP
