class_name HarbourMesh
extends RefCounted
## Geometry of the harbour basins ([HarbourBasins]) in the city water: the surface (the river
## has its own, which ends there), the even ground, the upright quay walls and a paved
## strip along the quays. Heights beside a basin come from [WaterQuery].

## Height of the land at a quay and of the paved strip on it, just below the streets.
const LAND := 0.0
const APRON_Y := -0.03
## Width of the paved strip in m.
const APRON := HarbourBasins.QUAY
## Wall pieces are at most this long (m); the ground beside them may change along an edge.
const PIECE := 2.0
## Distance of the probes beside an edge in m.
const PROBE := 0.05

## Vertices and normals of the ground, of the walls and of the paved strip.
var ground := PackedVector3Array()
var walls := PackedVector3Array()
var wall_normals := PackedVector3Array()
var apron := PackedVector3Array()

var _basins: HarbourBasins
var _cover: Array[PackedVector2Array] = []


## Everything of [param basins] but the water; [param bands] are the rivers ([method bands]).
static func build(basins: HarbourBasins, bands: Array[PackedVector2Array]) -> HarbourMesh:
	var m := HarbourMesh.new()
	m._basins = basins
	m._cover.append_array(basins.outlines())
	m._cover.append_array(bands)
	var done: Array[PackedVector2Array] = []
	var order := basins.list.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["tiefe"] > b["tiefe"])
	for h: Dictionary in order:
		var y := WorldGround.Y_WATER - float(h["tiefe"])
		_fill(m.ground, without([h["punkte"]], done), y)
		done.append(h["punkte"])
	for h: Dictionary in basins.list:
		m._edges(h["punkte"], WorldGround.Y_WATER - float(h["tiefe"]))
	return m


## Surface of [param basins] without the rivers [param bands], every spot once.
static func water(basins: HarbourBasins, bands: Array[PackedVector2Array]) -> PackedVector3Array:
	var out := PackedVector3Array()
	var done := bands.duplicate()
	for outline: PackedVector2Array in basins.outlines():
		_fill(out, without([outline], done), WorldGround.Y_WATER)
		done.append(outline)
	return out


## Surfaces of the city rivers [param rivers] of [param widths] near [param area], as
## [CityWater] draws them.
static func bands(
	rivers: Array[PackedVector3Array], widths: PackedFloat32Array, area: Rect2
) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for r: int in rivers.size():
		var line := rivers[r]
		var half := widths[r] * 0.5
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for i: int in line.size():
			var c := Vector2(line[i].x, line[i].z)
			var a := line[maxi(i - 1, 0)]
			var b := line[mini(i + 1, line.size() - 1)]
			var box := Rect2(c, Vector2.ZERO).expand(Vector2(a.x, a.z)).expand(Vector2(b.x, b.z))
			var near := box.grow(half).intersects(area)
			if near:
				var side := Vector2(a.z - b.z, b.x - a.x).normalized() * half
				left.append(c + side)
				right.append(c - side)
			if left.size() > 1 and (not near or i == line.size() - 1):
				right.reverse()
				out.append(left + right)
			if not near:
				left = PackedVector2Array()
				right = PackedVector2Array()
	return out


## The pieces of [param shapes] outside of every polygon in [param cut].
static func without(shapes: Array, cut: Array[PackedVector2Array]) -> Array:
	var left := shapes
	for c: PackedVector2Array in cut:
		var next: Array = []
		for s: PackedVector2Array in left:
			next.append_array(Geometry2D.clip_polygons(s, c))
		left = next
	return left


## Triangles [param tris] without what lies in [param cut] (seen from above), heights kept.
static func cut_triangles(
	tris: PackedVector3Array, cut: Array[PackedVector2Array]
) -> PackedVector3Array:
	var out := PackedVector3Array()
	for t: int in range(0, tris.size(), 3):
		var tri := tris.slice(t, t + 3)
		if not meets(tri, cut):
			out.append_array(tri)
			continue
		var flat := _flat(tri)
		var plane := Plane(tris[t], tris[t + 1], tris[t + 2])
		for piece: PackedVector2Array in without([flat], cut):
			for i: int in Geometry2D.triangulate_polygon(piece):
				var p := piece[i]
				var y := (plane.d - plane.normal.x * p.x - plane.normal.z * p.y) / plane.normal.y
				out.append(Vector3(p.x, y, p.y))
	return out


static func _flat(tri: PackedVector3Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector3 in tri:
		out.append(Vector2(p.x, p.z))
	return out


## true if the triangle [param tri] seen from above reaches into a polygon of [param cut].
static func meets(tri: PackedVector3Array, cut: Array[PackedVector2Array]) -> bool:
	var flat := _flat(tri)
	if absf((flat[1] - flat[0]).cross(flat[2] - flat[0])) < 1e-4:
		return false
	for c: PackedVector2Array in cut:
		if not Geometry2D.intersect_polygons(flat, c).is_empty():
			return true
	return false


static func _fill(out: PackedVector3Array, shapes: Array, y: float) -> void:
	for s: PackedVector2Array in shapes:
		var idx := Geometry2D.triangulate_polygon(s)
		for t: int in range(0, idx.size(), 3):
			var p: Array[Vector3] = []
			for k: int in 3:
				p.append(Vector3(s[idx[t + k]].x, y, s[idx[t + k]].y))
			_tri(out, p[0], p[1], p[2], Vector3.UP)


## Triangle with its front (clockwise) towards [param facing].
static func _tri(
	out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, facing: Vector3
) -> void:
	if (b - a).cross(c - a).dot(facing) > 0.0:
		out.append_array([a, c, b])
	else:
		out.append_array([a, b, c])


## Walls along the outline [param pts] from the ground [param floor_y] up to the land or to the
## bed of the water beside it, and the paved strip where there is land. A strip goes on up to
## the river, and round a corner only if the next edge is a quay as well.
func _edges(pts: PackedVector2Array, floor_y: float) -> void:
	var runs: Array[Array] = []
	for i: int in pts.size():
		runs.append(_edge(pts, i, floor_y))
	for i: int in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		for r: Vector2 in runs[i]:
			var back := r.x > 0.0 or not runs[i - 1].is_empty()
			var on := r.y < 1.0 or not runs[(i + 1) % pts.size()].is_empty()
			_pave(a.lerp(b, r.x), a.lerp(b, r.y), _outward(pts, a, b), back, on)


## The walls of edge [param i]; its stretches with land behind them, start and end along the edge
## (0..1). An edge that is mostly water, with land for less than two strip widths, is no quay.
func _edge(pts: PackedVector2Array, i: int, floor_y: float) -> Array[Vector2]:
	var a := pts[i]
	var b := pts[(i + 1) % pts.size()]
	var n := maxi(1, ceili(a.distance_to(b) / PIECE))
	var out := _outward(pts, a, b)
	var found: Array[Vector2] = []
	var run := -1
	for k: int in n + 1:
		var from := a.lerp(b, float(k) / n)
		var land := k < n and _piece(from, a.lerp(b, float(k + 1) / n), out, floor_y)
		if land and run < 0:
			run = k
		elif not land and run >= 0:
			if k - run == n or a.distance_to(b) * (k - run) / n >= 2.0 * APRON:
				found.append(Vector2(run, k) / n)
			run = -1
	return found


static func _outward(pts: PackedVector2Array, a: Vector2, b: Vector2) -> Vector2:
	var out := (b - a).orthogonal().normalized()
	return -out if Geometry2D.is_point_in_polygon((a + b) * 0.5 + out * PROBE, pts) else out


## One wall piece; true if land lies behind it.
func _piece(a: Vector2, b: Vector2, out: Vector2, floor_y: float) -> bool:
	var probe := out * PROBE
	var mid := WaterQuery.at((a + b) * 0.5 + probe)
	var ya := LAND
	var yb := LAND
	if mid.wet():
		ya = _bed(a + probe)
		yb = _bed(b + probe)
	if maxf(ya, yb) <= floor_y + 0.01:
		return false
	var c := [
		Vector3(a.x, floor_y, a.y),
		Vector3(b.x, floor_y, b.y),
		Vector3(b.x, yb, b.y),
		Vector3(a.x, ya, a.y)
	]
	var facing := Vector3(-out.x, 0.0, -out.y)
	_tri(walls, c[0], c[1], c[2], facing)
	_tri(walls, c[0], c[2], c[3], facing)
	for _i: int in 6:
		wall_normals.append(facing)
	return not mid.wet()


static func _bed(p: Vector2) -> float:
	var s := WaterQuery.at(p)
	return s.bed + 0.03 if s.wet() else WaterQuery.CITY_EDGE


## Paved strip behind the quay from [param a] to [param b], round its corners too if [param back]
## and [param on] say so.
func _pave(a: Vector2, b: Vector2, out: Vector2, back: bool, on: bool) -> void:
	var along := (b - a).normalized() * APRON
	var from := a - along if back else a
	var to := b + along if on else b
	var strip := PackedVector2Array([from, to, to + out * APRON, from + out * APRON])
	var parts := without([strip], _cover)
	_fill(apron, parts, APRON_Y)
	for p: PackedVector2Array in parts:
		_cover.append(p)
