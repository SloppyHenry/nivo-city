class_name BridgeDecks
extends RefCounted
## Marked bridges from `plan.bridges` (e.g. the Broadway bridge): roadway plus
## fascia, railing and neon strip – even if the bridge is flat.

## Class of the bridge street (the Broadway bridge is a main street).
const CLS := StreetGraph.Class.MAIN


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
		BridgeMesher.add_marked(deck, glow, poly.points, half, ground)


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
