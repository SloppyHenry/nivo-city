class_name StreetPlazaEnds
extends RefCounted
## Intended street ends of the generated plan: at square edges (Broadway squares
## close off the grid streets), gates and turnarounds. They are not
## extended and not reported as loose; grid leftovers at the square edge are dropped.


## Remembers degree-1 nodes at a square edge ([rims]), gate, turnaround or square center
## as intended ends ([member StreetGraph.anchored_ends]).
static func mark(graph: StreetGraph, rims: Array[Vector2], plan: StreetPlanData) -> void:
	var tor: Array[Vector2] = []
	for g: StreetPlanData.Point in plan.gates + plan.cul_de_sacs:
		tor.append(Vector2(g.point.x, g.point.z))
	var mid: Array[Vector2] = []
	for pl: StreetPlanData.Plaza in plan.plazas:
		mid.append(Vector2(pl.center.x, pl.center.z))
	graph.anchored_ends = {}
	for n: int in graph.nodes.size():
		if graph.degree_of(n) != 1:
			continue
		var p := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		if _near_any(p, rims, 2.0) or _near_any(p, mid, 25.0):
			graph.anchored_ends[n] = "platz"
		elif _near_any(p, tor, 2.0):
			graph.anchored_ends[n] = "tor"


static func _near_any(p: Vector2, points: Array[Vector2], tol: float) -> bool:
	for q: Vector2 in points:
		if p.distance_to(q) < tol:
			return true
	return false


## Grid leftovers at the square edge (ends with `anchored_ends` = "platz"), shorter than
## [constant StreetRules.DEAD_END_MAX] and at a junction with four arms:
## they are dropped (+ becomes T). Other dead ends stay as drawn.
static func prune_stubs(graph: StreetGraph) -> void:
	var changed := true
	while changed:
		changed = false
		for i: int in graph.edges.size():
			var e := graph.edges[i]
			if StreetRules.is_major(e.cls):
				continue
			var end := (
				e.a if graph.degree_of(e.a) == 1 else (e.b if graph.degree_of(e.b) == 1 else -1)
			)
			if end < 0 or graph.anchored_ends.get(end, "") != "platz":
				continue
			if graph.degree_of(e.a + e.b - end) < 4:
				continue
			if StreetMesher.path_length(e.points) < StreetRules.DEAD_END_MAX:
				graph.edges.remove_at(i)
				changed = true
				break
