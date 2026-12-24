class_name CityWater
extends RefCounted
## Mesh of the flat city water (lakes and rivers of the world map, [WorldGround]) with the
## vertex data the water shader needs; same layout as [WaterMesh]. It has no bed.

const DEPTH := 0.9
## Corners of a river piece: point offset (x) and side (y).
const QUAD: Array[Vector2i] = [
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, -1),
	Vector2i(0, 1),
	Vector2i(1, -1),
	Vector2i(1, 1),
]

var _verts := PackedVector3Array()
var _uvs := PackedVector2Array()
var _cols := PackedColorArray()
var _tangents := PackedFloat32Array()


## Mesh arrays of all rivers and lakes of [param data] at height [param y]; empty if none.
## [param cut]: outlines of the harbour basins, which have a surface of their own.
static func build(
	data: Dictionary, y: float, min_width: float, cut: Array[PackedVector2Array] = []
) -> Array:
	var c := CityWater.new()
	for lake: Dictionary in data.get("lakes", []):
		for v: Vector3 in WorldGround.polygon_tris(lake["polygon"], y):
			c._add(v, Vector2(v.x, v.z), Color(DEPTH, 0.0, 0.0, 0.0), Vector2.RIGHT)
	for r: Dictionary in data.get("rivers", []):
		c._river(r["points"], maxf(float(r.get("width", min_width)), min_width) * 0.5, y)
	if not cut.is_empty():
		c = c._without(cut)
	return c._arrays()


## Mesh arrays of still water over the triangles [param tris] (a harbour basin).
static func still(tris: PackedVector3Array) -> Array:
	var c := CityWater.new()
	for v: Vector3 in tris:
		c._add(v, Vector2(v.x, v.z), Color(DEPTH, 0.0, 0.0, 0.0), Vector2.RIGHT)
	return c._arrays()


## Places on the rivers and lakes for [CityMirror], at most [param step] m apart on rivers.
static func places(data: Dictionary, y: float, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for lake: Dictionary in data.get("lakes", []):
		var mid := Vector2.ZERO
		for p: Array in lake["polygon"]:
			mid += _pt(p) / (lake["polygon"] as Array).size()
		for p: Array in lake["polygon"]:
			var q := _pt(p).lerp(mid, 0.2)
			out.append(Vector3(q.x, y, q.y))
	for r: Dictionary in data.get("rivers", []):
		var pts: Array = r["points"]
		# Wide rivers also near both banks: from there the houses stand where they are seen.
		var bank := float(r.get("width", 0.0)) * 0.35
		for i: int in pts.size() - 1:
			var a := _pt(pts[i])
			var b := _pt(pts[i + 1])
			var n := maxi(1, ceili(a.distance_to(b) / step))
			for k: int in n:
				var q := a.lerp(b, float(k) / n)
				var side := (b - a).orthogonal().normalized() * bank
				for o: Vector2 in [q] if bank < 10.0 else [q - side, q, q + side]:
					out.append(Vector3(o.x, y, o.y))
	return out


## The same surface without what lies in [param cut]: cut pieces keep the look of their triangle.
func _without(cut: Array[PackedVector2Array]) -> CityWater:
	var out := CityWater.new()
	for t: int in range(0, _verts.size(), 3):
		var tri := _verts.slice(t, t + 3)
		if not HarbourMesh.meets(tri, cut):
			for k: int in 3:
				out._add(_verts[t + k], _uvs[t + k], _cols[t], _side(t + k))
			continue
		for p: Vector3 in HarbourMesh.cut_triangles(tri, cut):
			var w := Geometry3D.get_triangle_barycentric_coords(p, tri[0], tri[1], tri[2])
			var uv := _uvs[t] * w.x + _uvs[t + 1] * w.y + _uvs[t + 2] * w.z
			out._add(p, uv, _cols[t], _side(t) * w.x + _side(t + 1) * w.y + _side(t + 2) * w.z)
	return out


func _side(i: int) -> Vector2:
	return Vector2(_tangents[i * 4], _tangents[i * 4 + 2])


func _arrays() -> Array:
	if _verts.is_empty():
		return []
	var up := PackedVector3Array()
	up.resize(_verts.size())
	up.fill(Vector3.UP)
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _verts
	a[Mesh.ARRAY_NORMAL] = up
	a[Mesh.ARRAY_TANGENT] = _tangents
	a[Mesh.ARRAY_TEX_UV] = _uvs
	a[Mesh.ARRAY_COLOR] = _cols
	return a


func _river(points: Array, half: float, y: float) -> void:
	var n := points.size()
	var col := Color(DEPTH, 0.0, 1.0, minf(half / WaterMesh.WIDE, 1.0))
	var sides := PackedVector2Array()
	var way := PackedFloat32Array()
	for i: int in n:
		var d := _pt(points[mini(i + 1, n - 1)]) - _pt(points[maxi(i - 1, 0)])
		sides.append(Vector2(-d.y, d.x).normalized())
		way.append(0.0 if i == 0 else way[i - 1] + _pt(points[i]).distance_to(_pt(points[i - 1])))
	for i: int in n - 1:
		for k: Vector2i in QUAD:
			var j := i + k.x
			var p := _pt(points[j]) + sides[j] * half * k.y
			_add(Vector3(p.x, y, p.y), Vector2(k.y, way[j]), col, sides[j])


func _add(v: Vector3, uv: Vector2, col: Color, side: Vector2) -> void:
	_verts.append(v)
	_uvs.append(uv)
	_cols.append(col)
	_tangents.append_array(PackedFloat32Array([side.x, 0.0, side.y, 1.0]))


static func _pt(p: Array) -> Vector2:
	return Vector2(float(p[0]), float(p[1]))
