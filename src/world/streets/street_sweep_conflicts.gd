class_name StreetSweepConflicts
extends RefCounted
## Map spots the swept meshing cannot join: a ribbon overlapping another edge's ribbon or
## a foreign junction without sharing a node with it (e.g. a street crossing 1.5 m beside
## a node). Only these ribbons are clipped ([StreetClip]); later ones give way, as the
## old meshing did for every ribbon.

## Overlaps below this area (m²) are touching, not crossing.
const MIN_AREA := 0.05
## Cell size of the box hash in m.
const CELL := 64.0


## Edge index -> true for ribbons among [list] that overlap a foreign ribbon or junction.
static func find(graph: StreetGraph, list: Array[int], jd: Dictionary) -> Dictionary:
	var strips := {}
	var cells := {}
	for i: int in list:
		var e := graph.edges[i]
		var len := StreetMesher.path_length(e.points)
		var s0 := StreetMesher._cut(jd, "pull_sw", e.a, i)
		var s1 := len - StreetMesher._cut(jd, "pull_sw", e.b, i)
		if s1 - s0 > 0.1:
			strips[i] = StreetCluster.strip(e, StreetGraph.band_half(e.cls), s0, s1)
			_hash(cells, MeshFocus.edge_box(e), i)
	var out := {}
	for i: int in strips:
		for j: int in _near(cells, MeshFocus.edge_box(graph.edges[i])):
			if j > i and strips.has(j) and not _joined(graph, jd, i, j):
				if _overlap([strips[i]], strips[j]):
					out[i] = true
					out[j] = true
	var list_cl := StreetJunction.clusters(graph)
	for k: int in list_cl.size():
		var cl: StreetJunction.Cluster = list_cl[k]
		for i: int in _near(cells, MeshFocus.cluster_box(cl)):
			if strips.has(i) and not cl.edges.has(i) and _overlap(cl.hull, strips[i]):
				out[i] = true
	return out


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
