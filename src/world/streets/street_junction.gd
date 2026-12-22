class_name StreetJunction
extends RefCounted
## Junctions as clusters: every node gets its model from
## [StreetNodeShape]; nodes whose areas overlap or whose edge is
## shorter than both cutbacks plus [constant StreetRules.MIN_RIBBON] form
## a cluster. The edge in between is "absorbed" (no ribbon, strip
## in the area). From the merged outlines each cluster gets asphalt,
## sidewalk and curb areas ([method clusters]).

## Length of the helper strips for intersection tests in m.
const STRIP_LEN := 200.0
## Areas smaller than this don't count as overlap (m²).
const MIN_OVERLAP_AREA := 0.05


## A cluster of one or more nodes with the finished areas.
class Cluster:
	extends RefCounted
	var nodes: Array[int] = []
	var edges: Array[int] = []
	var absorbed: Array[int] = []
	## Swept meshing: edges with both ends in the cluster, part of its area (no ribbon).
	var inner: Array[int] = []
	var asphalt: Array = []
	var sidewalk: Array = []
	var curb: Array = []
	var hull: Array = []


## Per node: "polys" (roadway area of the cluster), "hull" (outer sidewalk edge),
## "pull" (edge -> cutback from the node), "capped" (edge -> absorbed), "cluster",
## "type" (node type), "shape" ([StreetNodeShape]). Nodes with only one arm
## are missing, except turnarounds.
static func junction_data(graph: StreetGraph) -> Dictionary:
	_ensure(graph)
	return cache_of(graph)["data"]


## All clusters (array of [Cluster]).
static func clusters(graph: StreetGraph) -> Array:
	_ensure(graph)
	return cache_of(graph)["clusters"]


## Absorbierte Kanten (Kantenindex -> true).
static func absorbed(graph: StreetGraph) -> Dictionary:
	_ensure(graph)
	return cache_of(graph)["absorbed"]


## Junction cache of the current mode: classic in [member StreetGraph.junction_cache], the
## swept one ([member StreetSweep.meshing]) beside it under "swept".
static func cache_of(graph: StreetGraph) -> Dictionary:
	if not StreetSweep.active(graph):
		return graph.junction_cache
	if not graph.junction_cache.has("swept"):
		graph.junction_cache["swept"] = {}
	return graph.junction_cache["swept"]


static func _ensure(graph: StreetGraph) -> void:
	if cache_of(graph).has("data"):
		return
	var shapes := {}
	var inc := incidence(graph)
	for n: int in graph.nodes.size():
		var deg := inc[n].size()
		if deg >= 2 or (deg == 1 and graph.cul_nodes.has(n)):
			shapes[n] = StreetNodeShape.build(graph, n, graph.cul_nodes.has(n), inc[n])
	var gone := _absorbed_edges(graph, shapes)
	var groups := StreetCluster.group(graph, shapes, gone)
	var list: Array = []
	var data := {}
	for g: Array in groups:
		var cl := StreetCluster.make(graph, shapes, g, gone, inc)
		list.append(cl)
		for n: int in cl.nodes:
			data[n] = _node_entry(shapes[n], cl, list.size() - 1, gone)
	if StreetSweep.active(graph):
		StreetClusterMouths.fix(graph, list, shapes)
		StreetClusterMouths.smooth(graph, list, data)
	var cache := cache_of(graph)  # fetched late: the rules may have reset the cache
	cache["data"] = data
	cache["clusters"] = list
	cache["absorbed"] = gone


static func _node_entry(
	shape: StreetNodeShape, cl: Cluster, idx: int, gone: Dictionary
) -> Dictionary:
	var capped := {}
	for k: int in shape.arms.size():
		capped[shape.arms[k]["i"]] = gone.has(shape.arms[k]["i"])
	return {
		"polys": cl.asphalt,
		"hull": cl.hull,
		"pull": shape.cut_of,
		"pull_sw": shape.cut_sw_of,
		"capped": capped,
		"cluster": idx,
		"type": shape.type,
		"shape": shape
	}


## Edges shorter than both cutbacks plus the minimum ribbon.
static func _absorbed_edges(graph: StreetGraph, shapes: Dictionary) -> Dictionary:
	var out := {}
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		var cut := 0.0
		for n: int in [e.a, e.b]:
			if shapes.has(n):
				cut += shapes[n].cut_of.get(i, 0.0)
		if StreetMesher.path_length(e.points) < cut + StreetRules.MIN_RIBBON:
			if shapes.has(e.a) or shapes.has(e.b):
				out[i] = true
	return out


## Incident edges per node in ascending order (one pass over
## all edges instead of a search per node).
static func incidence(graph: StreetGraph) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	out.resize(graph.nodes.size())
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		for n: int in [e.a] if e.a == e.b else [e.a, e.b]:
			var list := out[n]
			list.append(i)  # value type: append and write back
			out[n] = list
	return out


## Arms of node [n]: per incident edge {"i", "dir", "half", "band", "len", "cls"}.
## [edges]: incident edges, if already known ([method incidence]).
static func arms_of(
	graph: StreetGraph, n: int, edges: PackedInt32Array = PackedInt32Array()
) -> Array:
	var arms: Array = []
	var list := edges
	if list.is_empty():
		list = PackedInt32Array(range(graph.edges.size()))
	for i: int in list:
		var e := graph.edges[i]
		if e.a == n or e.b == n:
			var arm := {"i": i, "dir": end_tangent(e, n, graph), "cls": e.cls}
			arm["half"] = StreetGraph.road_half(e.cls)
			arm["band"] = StreetGraph.band_half(e.cls)
			arm["len"] = StreetMesher.path_length(e.points)
			arms.append(arm)
	return arms


## Distance from the node along [d_i] from which the half strip (width ±[w_i])
## is clear of the other arm's half strip (±[w_j]).
static func overlap_pull(d_i: Vector2, w_i: float, d_j: Vector2, w_j: float) -> float:
	var a := rect(Vector2.ZERO, d_i, 0.0, STRIP_LEN, w_i)
	var b := rect(Vector2.ZERO, d_j, 0.0, STRIP_LEN, w_j)
	var best := 0.0
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
		for v: Vector2 in poly:
			best = maxf(best, v.dot(d_i))
	return best


## Rectangle along [dir] from [c], from [s0] to [s1], lateral ±[half].
static func rect(c: Vector2, dir: Vector2, s0: float, s1: float, half: float) -> PackedVector2Array:
	var perp := Vector2(-dir.y, dir.x) * half
	return PackedVector2Array(
		[c + dir * s0 - perp, c + dir * s0 + perp, c + dir * s1 + perp, c + dir * s1 - perp]
	)


## Tangent of edge [e] at node [n] (direction away from the node): direction
## of the first or last polyline segment, not the chord to the neighbor.
static func end_tangent(e: StreetGraph.Edge, n: int, graph: StreetGraph) -> Vector2:
	var pts := e.points
	var p := Vector2.ZERO
	if pts.size() >= 2:
		var k := pts.size()
		p = Vector2(pts[1].x - pts[0].x, pts[1].z - pts[0].z)
		if e.a != n:
			p = Vector2(pts[k - 2].x - pts[k - 1].x, pts[k - 2].z - pts[k - 1].z)
	else:
		var other: int = e.b if e.a == n else e.a
		p = Vector2(
			graph.nodes[other].x - graph.nodes[n].x, graph.nodes[other].z - graph.nodes[n].z
		)
	return p.normalized() if p.length_squared() > 1e-12 else Vector2(1, 0)
