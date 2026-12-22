class_name StreetClusterMouths
extends RefCounted
## Swept meshing: in clusters of several nodes the merged outline can swallow an arm's
## mouth (a turnaround disc over the next junction's arm). Such a mouth moves out along
## its arm until the cross-section lies outside the area, and the area gets the piece of
## roadway in between, so arm and cluster meet on the outline again.

## Search step along the arm (m) and the furthest the mouth may move (share of the edge).
const STEP := 0.25
const MAX_SHARE := 0.45
## The area must also stay this far (m) from the roadway edge at the mouth, so the kink where
## the merged outlines meet has room to be rounded ([method smooth]).
const SIDE_ROOM := 3.0


## Fixes all clusters of [list] (shapes: node -> [StreetNodeShape]).
static func fix(graph: StreetGraph, list: Array, shapes: Dictionary) -> void:
	for cl: StreetJunction.Cluster in list:
		if cl.nodes.size() < 2:
			continue
		for n: int in cl.nodes:
			var sh: StreetNodeShape = shapes[n]
			for i: int in sh.cut_sw_of:
				if not cl.absorbed.has(i) and not cl.inner.has(i):
					_move(graph, cl, sh, n, i)


static func _move(
	graph: StreetGraph, cl: StreetJunction.Cluster, sh: StreetNodeShape, n: int, i: int
) -> void:
	var e := graph.edges[i]
	var len := StreetMesher.path_length(e.points)
	var half := StreetGraph.road_half(e.cls)
	var c0: float = sh.cut_sw_of[i]
	var c := c0
	while c < len * MAX_SHARE and _swallowed(cl, e, n, len, c, half):
		c += STEP
	if c == c0 or c >= len * MAX_SHARE:
		return
	c = minf(c + SIDE_ROOM, len * MAX_SHARE)
	sh.cut_sw_of[i] = c
	var s0 := c0 if e.a == n else len - c
	var s1 := c if e.a == n else len - c0
	var road := StreetCluster.strip(e, half, s0 - 0.05, s1)
	var band := StreetCluster.strip(e, StreetGraph.band_half(e.cls), s0 - 0.05, s1)
	cl.asphalt = StreetPolygons.union(cl.asphalt + [road])
	cl.hull = StreetPolygons.union(cl.hull + [band])


## Does edge [e]'s roadway (or the strip [constant SIDE_ROOM] beside it) lie inside the area
## 0.1 m beyond its cross-section [c] m from node [n]?
static func _swallowed(
	cl: StreetJunction.Cluster, e: StreetGraph.Edge, n: int, len: float, c: float, half: float
) -> bool:
	var probe := c + 0.1  # just beyond the mouth: a mouth on the outline is free there
	var at := StreetMesher.point_at(e.points, probe if e.a == n else len - probe)
	var p: Vector3 = at[0]
	var left := Vector2(-at[1].y, at[1].x) * (half - 0.05)
	var beside := left * ((half + SIDE_ROOM) / (half - 0.05))
	var mid := Vector2(p.x, p.z)
	for q: Vector2 in [mid + left, mid - left, mid + beside, mid - beside]:
		for poly: PackedVector2Array in cl.asphalt:
			if (
				Geometry2D.is_point_in_polygon(q, poly)
				and not Geometry2D.is_polygon_clockwise(poly)
			):
				return true
	return false


## Rounds the kinks of merged outlines ([method StreetCurbCurve.smooth_ring]); the arms'
## mouths stay exactly where they are.
static func smooth(graph: StreetGraph, list: Array, data: Dictionary) -> void:
	for cl: StreetJunction.Cluster in list:
		if cl.nodes.size() < 2:
			continue
		var mouths := StreetJunctionMesh.mouths_of(graph, cl, data)
		for k: int in cl.asphalt.size():
			var poly: PackedVector2Array = cl.asphalt[k]
			if poly.size() < 3 or Geometry2D.is_polygon_clockwise(poly):
				continue
			var ring := StreetPolygons.clean(poly)
			var fixed: Array[bool] = []
			for tag: int in StreetJunctionMesh._snap(ring, mouths):
				fixed.append(tag >= 0)
			cl.asphalt[k] = StreetCurbCurve.smooth_ring(ring, fixed)
