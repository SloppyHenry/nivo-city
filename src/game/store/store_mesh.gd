class_name StoreMesh
extends RefCounted
## Collects simple shapes into one mesh with colours per vertex, so all furniture of a shop
## and every ware cost one draw call per material. Lengths in metres.

## Materials: matt, shining by itself, clear pane.
enum Kind { SOLID, GLOW, GLASS }

const GLASS_ALPHA := 0.16

static var _mats: Array[StandardMaterial3D] = []

## Frame of the next shapes.
var xf := Transform3D.IDENTITY
var _verts: Array[PackedVector3Array] = [[], [], []]
var _norms: Array[PackedVector3Array] = [[], [], []]
var _cols: Array[PackedColorArray] = [[], [], []]


## A box around [param mid].
func box(mid: Vector3, size: Vector3, color: Color, kind := Kind.SOLID) -> void:
	taper(mid, size, 1.0, color, kind)


## A box whose top is [param top] times as wide and deep as its bottom.
func taper(mid: Vector3, size: Vector3, top: float, color: Color, kind := Kind.SOLID) -> void:
	var h := size * 0.5
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		low.append(mid + Vector3(c.x * h.x, -h.y, c.y * h.z))
		high.append(mid + Vector3(c.x * h.x * top, h.y, c.y * h.z * top))
	quad(high[0], high[1], high[2], high[3], color, kind)
	quad(low[3], low[2], low[1], low[0], color, kind)
	for i: int in 4:
		var k := (i + 1) % 4
		quad(low[i], low[k], high[k], high[i], color, kind)


## A flat face, corners in order; it is seen from the side its corners run clockwise on.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, kind := Kind.SOLID) -> void:
	tri(a, b, c, color, kind)
	tri(a, c, d, color, kind)


func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, kind := Kind.SOLID) -> void:
	var pa := xf * a
	var pb := xf * b
	var pc := xf * c
	var n := (pc - pa).cross(pb - pa).normalized()
	_verts[kind].append_array([pa, pb, pc])
	_norms[kind].append_array([n, n, n])
	_cols[kind].append_array([color, color, color])


## A turned body: [param rings] holds radius and height from bottom to top.
func lathe(
	rings: PackedVector2Array, at: Vector3, color: Color, sides := 8, kind := Kind.SOLID
) -> void:
	for r: int in rings.size() - 1:
		for s: int in sides:
			var p := _ring(rings[r], at, s, sides)
			var q := _ring(rings[r], at, s + 1, sides)
			var p1 := _ring(rings[r + 1], at, s, sides)
			var q1 := _ring(rings[r + 1], at, s + 1, sides)
			quad(p, q, q1, p1, color, kind)


## An egg-shaped body that fills [param size] around [param mid].
func ball(mid: Vector3, size: Vector3, color: Color, sides := 7) -> void:
	var before := xf
	xf = xf * Transform3D(Basis.from_scale(size * 0.5), mid)
	var rings := PackedVector2Array()
	for i: int in 5:
		var a := (float(i) / 4.0 - 0.5) * PI
		rings.append(Vector2(cos(a), sin(a)))
	lathe(rings, Vector3.ZERO, color, sides)
	xf = before


## The mesh with one surface per used material; null if nothing was added.
func build() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for k: int in 3:
		if _verts[k].is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _verts[k]
		arrays[Mesh.ARRAY_NORMAL] = _norms[k]
		arrays[Mesh.ARRAY_COLOR] = _cols[k]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _mat(k))
	return mesh if mesh.get_surface_count() > 0 else null


## The node's transform for something at [param x], [param y], [param z] facing [param deg]
## (0 = −Z), as in the plans of [StoreRules].
static func placed(x: float, y: float, z: float, deg: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(deg)), Vector3(x, y, z))


static func _ring(ring: Vector2, at: Vector3, s: int, sides: int) -> Vector3:
	var a := TAU * float(s) / float(sides)
	return at + Vector3(cos(a) * ring.x, ring.y, sin(a) * ring.x)


static func _mat(kind: int) -> StandardMaterial3D:
	if _mats.is_empty():
		for k: int in 3:
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.roughness = 0.85
			if k == Kind.GLOW:
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			elif k == Kind.GLASS:
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.roughness = 0.1
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
			_mats.append(m)
	return _mats[kind]
