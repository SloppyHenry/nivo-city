class_name StreetCutEnds
extends RefCounted
## Artificial ends of a partial plan: roads trimmed at the rim of a rebuild window
## ([RoadSubPlan]). They are no real dead ends, so the network rules leave them alone
## (no stub removal, no snapping or extension, no turnaround).


## Key of a cut point (cm grid).
static func key(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x * 100.0), roundi(p.y * 100.0))


## Is node [n] a cut end of [cut] (key -> true; empty in a whole plan)?
static func has(cut: Dictionary, graph: StreetGraph, n: int) -> bool:
	if cut.is_empty():
		return false
	var p := graph.nodes[n]
	return cut.has(key(Vector2(p.x, p.z)))
