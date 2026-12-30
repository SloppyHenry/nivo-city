class_name StreetMesher
extends RefCounted
## Pure mesh geometry of the street network: asphalt ribbons along the
## edges (class width), junction polygons (union of the arms' cutback
## rectangles), turnaround discs (r = 11 m), sidewalk and curb bands
## along the edge where the class has a sidewalk (curb at the
## roadway edge, on the sidewalk side). Vertex y from the
## edge points. No nodes.

## Height offset of the bands above the edge y.
const Y_OFFSET := 0.05
const SIDEWALK_LIFT := 0.08
const CURB_LIFT := 0.08  # flush with the sidewalk ([StreetSweep])
## Polyline corners closer than this to the previous cross-section are skipped (m).
const MIN_FRAME_GAP := 0.3
## Width of the curb in m.
const CURB_WIDTH := StreetRules.CURB_WIDTH


## A triangle surface with world UV (uv = xz).
class Surface:
	extends RefCounted
	## Share of its area an upright triangle shows from above at most (rounding).
	const UPRIGHT := 0.01
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var tris: int = 0
	## Optional precomputed normals (cache); empty = compute while building.
	var normals: PackedVector3Array = PackedVector3Array()

	## Quad facing up (Godot: front = clockwise seen from
	## above, i.e. the right-hand normal points to -y).
	func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var base := verts.size()
		verts.append_array(PackedVector3Array([a, b, c, d]))
		for v: Vector3 in [a, b, c, d]:
			uvs.append(Vector2(v.x, v.z))
		if turn(a, b, c) > 0.0:
			indices.append_array(
				PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3])
			)
		else:
			indices.append_array(
				PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2])
			)
		tris += 2

	## Triangle facing up (winding is flipped if needed); one standing upright stays as it is.
	func add_tri(a: Vector3, b: Vector3, c: Vector3) -> void:
		if turn(a, b, c) < 0.0 and not is_upright(a, b, c):
			var tmp := b
			b = c
			c = tmp
		var base := verts.size()
		verts.append_array(PackedVector3Array([a, b, c]))
		for v: Vector3 in [a, b, c]:
			uvs.append(Vector2(v.x, v.z))
		indices.append_array(PackedInt32Array([base, base + 1, base + 2]))
		tris += 1

	## True for a triangle without area seen from above, like the front of a curb.
	static func is_upright(a: Vector3, b: Vector3, c: Vector3) -> bool:
		return absf(turn(a, b, c)) < UPRIGHT * (b - a).cross(c - a).length()

	## Winding in the xz plane; > 0 means clockwise seen from above.
	static func turn(a: Vector3, b: Vector3, c: Vector3) -> float:
		return (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)


## All surfaces of the network plus triangle counts.
class MeshSet:
	extends RefCounted
	var asphalt := Surface.new()
	var sidewalk := Surface.new()
	var curb := Surface.new()
	var tri_counts := {}


## Builds all surfaces from the car graph. Ribbons start and end at the
## cutback lines of the junction models ([StreetJunction]); absorbed edges
## have no ribbon (their strip is in the junction area). Junction
## areas, sidewalk corners and curb rings come from the clusters.
static func build(graph: StreetGraph, plan: StreetPlanData, focus: Rect2 = Rect2()) -> MeshSet:
	if StreetSweep.wanted():
		return StreetSweep.build_swept(graph, plan, focus)
	StreetTurnRoom.apply(graph, plan)
	var meshes := MeshSet.new()
	var ribbons: Array[MeshSet] = []
	var jd := StreetJunction.junction_data(graph)
	var gone := StreetJunction.absorbed(graph)
	for i: int in graph.edges.size():
		if not gone.has(i) and MeshFocus.wanted(focus, MeshFocus.edge_box(graph.edges[i])):
			var rb := MeshSet.new()
			_edge_ribbons(rb, graph.edges[i], i, jd)
			ribbons.append(rb)
	var cut_a: Array = []
	var cut_b: Array = []
	var cut_c: Array = []
	var ys := {"a": PackedFloat32Array(), "b": PackedFloat32Array(), "c": PackedFloat32Array()}
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		if not MeshFocus.wanted(focus, MeshFocus.cluster_box(cl)):
			continue
		_emit(meshes.asphalt, graph, cl, cl.asphalt, Y_OFFSET)
		_emit(meshes.sidewalk, graph, cl, cl.sidewalk, Y_OFFSET + SIDEWALK_LIFT)
		_emit(meshes.curb, graph, cl, cl.curb, Y_OFFSET + CURB_LIFT)
		_cutters(graph, cl, cl.asphalt, cut_a, ys["a"])
		_cutters(graph, cl, cl.hull, cut_b, ys["b"])
		_cutters(graph, cl, cl.curb, cut_c, ys["c"])
		_cutters(graph, cl, cl.asphalt, cut_c, ys["c"])
	var ra: Array = []
	var rs: Array = []
	var rc: Array = []
	for rb: MeshSet in ribbons:
		ra.append(rb.asphalt)
		rs.append(rb.sidewalk)
		rc.append(rb.curb)
	_append(meshes.asphalt, StreetClip.layered(ra, cut_a, ys["a"]))
	_append(meshes.sidewalk, StreetClip.layered(rs, cut_b, ys["b"]))
	_append(meshes.curb, StreetClip.layered(rc, cut_c, ys["c"]))
	var road := StreetClip.surface_tris(meshes.asphalt)
	var road_y := StreetClip.surface_heights(meshes.asphalt)
	meshes.sidewalk = StreetClip.clip_surface(meshes.sidewalk, road, road_y)
	meshes.curb = StreetClip.clip_surface(meshes.curb, road, road_y)
	meshes.tri_counts = {
		"asphalt": meshes.asphalt.tris,
		"sidewalk": meshes.sidewalk.tris,
		"curb": meshes.curb.tris,
	}
	return meshes


## Triangles (xz) of all polygons of a cluster as cutters for
## [StreetClip], with height at the centroid (levels).
static func _cutters(
	graph: StreetGraph,
	cl: StreetJunction.Cluster,
	polys: Array,
	tris: Array,
	ys: PackedFloat32Array
) -> void:
	var centers := PackedVector2Array()
	for poly: PackedVector2Array in polys:
		for tri: PackedVector2Array in StreetPolygons.triangles(poly):
			tris.append(tri)
			centers.append((tri[0] + tri[1] + tri[2]) / 3.0)
	for y: float in StreetCluster.heights_at(graph, cl, centers):
		ys.append(y)


## Appends the triangles of [extra] to [surf].
static func _append(surf: Surface, extra: Surface) -> void:
	var base := surf.verts.size()
	surf.verts.append_array(extra.verts)
	surf.uvs.append_array(extra.uvs)
	for idx: int in extra.indices:
		surf.indices.append(idx + base)
	surf.tris += extra.tris


static func _cut(jd: Dictionary, key: String, n: int, i: int) -> float:
	return jd.get(n, {}).get(key, {}).get(i, 0.0)


## Asphalt, sidewalk and curb of an edge between the cutbacks of its ends.
static func _edge_ribbons(meshes: MeshSet, e: StreetGraph.Edge, i: int, jd: Dictionary) -> void:
	var half := StreetGraph.road_half(e.cls)
	var band := StreetGraph.band_half(e.cls)
	var len := path_length(e.points)
	var c0 := _cut(jd, "pull", e.a, i)
	var s1 := len - _cut(jd, "pull", e.b, i)
	ribbon(meshes.asphalt, e.points, -half, half, Y_OFFSET, c0, s1)
	if StreetGraph.SIDEWALK_WIDTH[e.cls] <= 0.0:
		return
	var y_c := Y_OFFSET + CURB_LIFT
	ribbon(meshes.curb, e.points, half, half + CURB_WIDTH, y_c, c0, s1)
	ribbon(meshes.curb, e.points, -half - CURB_WIDTH, -half, y_c, c0, s1)
	var w0 := _cut(jd, "pull_sw", e.a, i)
	var w1 := len - _cut(jd, "pull_sw", e.b, i)
	var y_sw := Y_OFFSET + SIDEWALK_LIFT
	ribbon(meshes.sidewalk, e.points, half, band, y_sw, w0, w1)
	ribbon(meshes.sidewalk, e.points, -band, -half, y_sw, w0, w1)


## Triangulated areas of a cluster; y from the edge heights at the border.
static func _emit(
	surf: Surface, graph: StreetGraph, cl: StreetJunction.Cluster, polys: Array, lift: float
) -> void:
	var pts := PackedVector2Array()
	for poly: PackedVector2Array in polys:
		for tri: PackedVector2Array in StreetPolygons.triangles(poly):
			pts.append_array(tri)
	var ys := StreetCluster.heights_at(graph, cl, pts)
	for k: int in range(0, pts.size(), 3):
		var v: Array[Vector3] = []
		for j: int in 3:
			v.append(Vector3(pts[k + j].x, ys[k + j] + lift, pts[k + j].y))
		surf.add_tri(v[0], v[1], v[2])


## Band strip from lateral [lo] to [hi] along the polyline from arc [s0]
## to [s1]. Cross-sections at the ends and at every intermediate point; mitered
## there (angle bisector), so arcs join without wedges/overlap.
static func ribbon(
	surf: Surface,
	points: Array[Vector3],
	lo: float,
	hi: float,
	y_off: float,
	s0: float = 0.0,
	s1: float = -1.0
) -> void:
	if s1 < 0.0:
		s1 = path_length(points)
	if s1 - s0 < 1e-3:
		return
	var prev_lo := Vector3.ZERO
	var prev_hi := Vector3.ZERO
	var first := true
	for fr: Array in frames(points, s0, s1):
		var pos: Vector3 = fr[0]
		var off: Vector2 = fr[1]
		var v_lo := Vector3(pos.x + off.x * lo, pos.y + y_off, pos.z + off.y * lo)
		var v_hi := Vector3(pos.x + off.x * hi, pos.y + y_off, pos.z + off.y * hi)
		if not first:
			surf.add_quad(prev_lo, prev_hi, v_hi, v_lo)
		first = false
		prev_lo = v_lo
		prev_hi = v_hi


## Cross-sections [Vector3 point, Vector2 lateral offset per m] from [s0] to [s1]:
## ends perpendicular to the tangent, intermediate points mitered (up to 120 degrees).
static func frames(points: Array[Vector3], s0: float, s1: float) -> Array:
	return _subdivide(frames_raw(points, s0, s1))


## Cross-sections only at the ends and polyline corners (see [method frames]).
static func frames_raw(points: Array[Vector3], s0: float, s1: float) -> Array:
	var start := point_at(points, s0)
	var out: Array = [[start[0], _left(start[1])]]
	var acc := 0.0
	var last := s0
	for j: int in range(1, points.size() - 1):
		var d0 := _seg_dir(points, j - 1)
		acc += Vector2(points[j].x - points[j - 1].x, points[j].z - points[j - 1].z).length()
		if acc <= last + MIN_FRAME_GAP or acc >= s1 - MIN_FRAME_GAP:
			continue
		last = acc
		var miter := _left(d0) + _left(_seg_dir(points, j))
		var k := miter.dot(_left(d0))
		miter = miter / k if k > 0.5 else _left(d0)
		out.append([points[j], miter])
	var end := point_at(points, s1)
	out.append([end[0], _left(end[1])])
	return out


## Inserts intermediate cross-sections (cutting precision) with their piece's exact normal.
static func _subdivide(fr: Array) -> Array:
	var out: Array = [fr[0]]
	for k: int in range(1, fr.size()):
		var a: Array = fr[k - 1]
		var b: Array = fr[k]
		var d := Vector2(b[0].x - a[0].x, b[0].z - a[0].z)
		var parts := ceili(d.length() / StreetRules.MAX_RIBBON_SEG)
		var n: Vector2 = _left(d.normalized()) if d.length_squared() > 1e-12 else a[1]
		for q: int in range(1, parts):
			out.append([(a[0] as Vector3).lerp(b[0], float(q) / float(parts)), n])
		out.append(b)
	return out


static func _left(d: Vector2) -> Vector2:
	return Vector2(-d.y, d.x)


static func _seg_dir(points: Array[Vector3], j: int) -> Vector2:
	var d := Vector2(points[j + 1].x - points[j].x, points[j + 1].z - points[j].z)
	return d.normalized() if d.length_squared() > 1e-12 else Vector2(1, 0)


## Point and tangent at arc length [s] on the polyline: [Vector3, Vector2].
static func point_at(points: Array[Vector3], s: float) -> Array:
	var acc := 0.0
	for j in points.size() - 1:
		var a := points[j]
		var b := points[j + 1]
		var seg := Vector2(b.x - a.x, b.z - a.z)
		var len := seg.length()
		if acc + len >= s and len > 1e-9:
			var t := (s - acc) / len
			return [a.lerp(b, t), seg / len]
		acc += len
	var last := points[points.size() - 1]
	var prev := points[points.size() - 2] if points.size() > 1 else last
	var d := Vector2(last.x - prev.x, last.z - prev.z)
	return [last, d.normalized() if d.length_squared() > 1e-12 else Vector2(1, 0)]


## Length of the polyline in the xz plane.
static func path_length(points: Array[Vector3]) -> float:
	var sum := 0.0
	for j in points.size() - 1:
		sum += Vector2(points[j + 1].x - points[j].x, points[j + 1].z - points[j].z).length()
	return sum
