class_name StreetSweepConflicts
extends RefCounted
## Map spots the swept meshing cannot join: a ribbon overlapping another edge's ribbon or
## a foreign junction without sharing a node with it (e.g. a street crossing 1.5 m beside
## a node). Only these ribbons are clipped ([StreetClip]); later ones give way, as the
## old meshing did for every ribbon.

## Overlaps below this area (m²) are touching, not crossing.
const MIN_AREA := 0.05
## Dead ends are grown by this much (m) to reach what they stop short of.
const GROW := 2.0
## Cell size of the box hash in m.
const CELL := 64.0
## Hops of mutually overlapping conflicts kept around a window.
const HOPS := 3


## Ribbons among [list] that overlap a foreign ribbon or junction: edge index ->
## the edge to build (dead ends grown by [constant GROW], so they reach the street they
## stop short of; the clipping then ends them exactly at its edge).
static func find(graph: StreetGraph, list: Array[int], jd: Dictionary) -> Dictionary:
	var edges := {}
	var strips := {}
	var cells := {}
	for i: int in list:
		var e := _grown(graph, i, jd)
		var len := StreetMesher.path_length(e.points)
		var s0 := StreetMesher._cut(jd, "pull_sw", e.a, i)
		var s1 := len - StreetMesher._cut(jd, "pull_sw", e.b, i)
		if s1 - s0 > 0.1:
			edges[i] = e
			strips[i] = StreetCluster.strip(e, StreetGraph.band_half(e.cls), s0, s1)
			_hash(cells, MeshFocus.edge_box(e), i)
	var out := {}
	for i: int in strips:
		for j: int in _near(cells, MeshFocus.edge_box(edges[i])):
			if j > i and strips.has(j) and not _joined(graph, jd, i, j):
				if _overlap([strips[i]], strips[j]):
					out[i] = edges[i]
					out[j] = edges[j]
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		for i: int in _near(cells, MeshFocus.cluster_box(cl)):
			if strips.has(i) and not cl.edges.has(i) and _overlap(cl.hull, strips[i]):
				out[i] = edges[i]
	return out


## The conflicts of [bad] that matter for [focus]: those touching it and, hop by hop,
## those overlapping a kept one (they clip each other). Empty focus keeps all.
static func around(graph: StreetGraph, bad: Dictionary, focus: Rect2) -> Dictionary:
	if focus.size == Vector2.ZERO:
		return bad
	var boxes := {}
	for i: int in bad:
		boxes[i] = MeshFocus.edge_box(bad[i])
	var keep := {}
	for i: int in bad:
		if focus.intersects(boxes[i], true):
			keep[i] = bad[i]
	for hop: int in HOPS:
		var more := {}
		for i: int in bad:
			if not keep.has(i):
				for j: int in keep:
					if (boxes[i] as Rect2).intersects(boxes[j], true):
						more[i] = bad[i]
						break
		if more.is_empty():
			break
		keep.merge(more)
	return keep


## Edge [i] with its square ends (anchored "platz") grown by [constant GROW] into the
## square; the paving leaves out exactly that band ([StreetPlazas]).
static func at_square(graph: StreetGraph, i: int) -> StreetGraph.Edge:
	var e := graph.edges[i]
	var a: bool = graph.anchored_ends.get(e.a, "") == "platz"
	var b: bool = graph.anchored_ends.get(e.b, "") == "platz"
	return _grow(e, a, b) if a or b else e


## Edge [i] with both dead ends (no junction model) grown straight by [constant GROW].
static func _grown(graph: StreetGraph, i: int, jd: Dictionary) -> StreetGraph.Edge:
	var e := graph.edges[i]
	if e.points.size() < 2 or (jd.has(e.a) and jd.has(e.b)):
		return at_square(graph, i)
	return _grow(e, not jd.has(e.a), not jd.has(e.b))


static func _grow(e: StreetGraph.Edge, at_a: bool, at_b: bool) -> StreetGraph.Edge:
	var pts: Array[Vector3] = e.points.duplicate()
	var n := pts.size()
	if at_a:
		pts.insert(0, pts[0] + (pts[0] - pts[1]).normalized() * GROW)
	if at_b:
		pts.append(pts[n - 1] + (pts[n - 1] - pts[n - 2]).normalized() * GROW)
	var g := StreetGraph.Edge.new()
	g.a = e.a
	g.b = e.b
	g.cls = e.cls
	g.points = pts
	return g


## Clips the ribbons [ribbons] (edge -> [StreetMesher.MeshSet]) against the junction
## footprints around them and against each other, then appends them to [meshes].
static func clip_into(
	meshes: StreetMesher.MeshSet, graph: StreetGraph, ribbons: Dictionary
) -> void:
	var box := Rect2()
	for i: int in ribbons:
		var b := MeshFocus.edge_box(graph.edges[i])
		box = b if box.size == Vector2.ZERO else box.merge(b)
	var cut: Array = []
	var ys := PackedFloat32Array()
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		if box.intersects(MeshFocus.cluster_box(cl)):
			StreetMesher._cutters(graph, cl, cl.hull, cut, ys)
	var lists: Array = [[], [], []]
	for i: int in ribbons:
		var rb: StreetMesher.MeshSet = ribbons[i]
		lists[0].append(rb.asphalt)
		lists[1].append(rb.curb)
		lists[2].append(rb.sidewalk)
	var road := StreetClip.layered(lists[0], cut, ys)
	var road_tris := StreetClip.surface_tris(road)
	var road_y := StreetClip.surface_heights(road)
	StreetMesher._append(meshes.asphalt, road)
	var curb := StreetClip.layered(lists[1], cut, ys)
	StreetMesher._append(meshes.curb, StreetClip.clip_surface(curb, road_tris, road_y))
	var walk := StreetClip.layered(lists[2], cut, ys)
	StreetMesher._append(meshes.sidewalk, StreetClip.clip_surface(walk, road_tris, road_y))


## Do edges [i] and [j] meet in a node or in one junction cluster?
static func _joined(graph: StreetGraph, jd: Dictionary, i: int, j: int) -> bool:
	var a := graph.edges[i]
	var b := graph.edges[j]
	for n: int in [a.a, a.b]:
		for m: int in [b.a, b.b]:
			if n == m:
				return true
			if jd.has(n) and jd.has(m) and jd[n]["cluster"] == jd[m]["cluster"]:
				return true
	return false


static func _overlap(polys: Array, strip: PackedVector2Array) -> bool:
	for poly: PackedVector2Array in polys:
		for part: PackedVector2Array in Geometry2D.intersect_polygons(poly, strip):
			if StreetPolygons.area(part) > MIN_AREA:
				return true
	return false


static func _hash(cells: Dictionary, box: Rect2, i: int) -> void:
	for cx: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for cz: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not cells.has(key):
				cells[key] = []
			cells[key].append(i)


static func _near(cells: Dictionary, box: Rect2) -> Array[int]:
	var seen := {}
	for cx: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for cz: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			for i: int in cells.get(Vector2i(cx, cz), []):
				seen[i] = true
	var out: Array[int] = []
	out.assign(seen.keys())
	return out
