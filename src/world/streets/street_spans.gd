class_name StreetSpans
extends RefCounted
## Usable sections of the edges between the junction areas:
## arc length [s0, s1] per edge, cutbacks from [StreetJunction]. Plus point and
## side helpers for everything at the roadside (lamps, traffic lights, furniture).


## A section: edge [edge] from [s0] to [s1] (arc length from [member StreetGraph.Edge.a]).
class Span:
	extends RefCounted
	var edge: int = -1
	var s0: float = 0.0
	var s1: float = 0.0


## All non-absorbed edges with their section between the node areas.
static func all(graph: StreetGraph) -> Array[Span]:
	var jd := StreetJunction.junction_data(graph)
	var gone := StreetJunction.absorbed(graph)
	var out: Array[Span] = []
	for i: int in graph.edges.size():
		if gone.has(i):
			continue
		var e := graph.edges[i]
		var sp := Span.new()
		sp.edge = i
		sp.s0 = jd.get(e.a, {}).get("pull", {}).get(i, 0.0)
		sp.s1 = StreetMesher.path_length(e.points) - jd.get(e.b, {}).get("pull", {}).get(i, 0.0)
		out.append(sp)
	return out


## Cutback of edge [i] at node [n] (0 without node area).
static func pull(graph: StreetGraph, n: int, i: int) -> float:
	var jd := StreetJunction.junction_data(graph)
	return jd.get(n, {}).get("pull", {}).get(i, 0.0)


## Point at [s] with lateral offset [lateral] (positive = left of direction a→b):
## [Vector3 position, Vector3 tangent a→b, Vector3 left].
static func frame_at(e: StreetGraph.Edge, s: float, lateral: float) -> Array:
	var pa: Array = StreetMesher.point_at(e.points, s)
	var p: Vector3 = pa[0]
	var d: Vector2 = pa[1]
	var left := Vector3(d.y, 0.0, -d.x)
	return [p + left * lateral, Vector3(d.x, 0.0, d.y), left]


## Arc length [d] measured from node [n], converted to the edge.
static func s_from(e: StreetGraph.Edge, n: int, d: float) -> float:
	return d if n == e.a else StreetMesher.path_length(e.points) - d
