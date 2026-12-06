class_name FurnitureMeshFix
extends RefCounted
## Repairs the street furniture GLBs before they are flattened:
## - signs: the plates have a gap where the pole column passes through and the
##   pole front lies in the plate face, so a pole stripe runs across the sign.
##   The pole is pulled [constant INSET] m behind every plate face and the gap is
##   closed with a quad in the plate's own surface.
## - flat sign decals (zero depth, e.g. the red STOP field) lie exactly on the
##   plate and flicker; they move [constant LIFT] m away from the mesh center.
## - neon bands and rims lie exactly on the body walls (trash can band) and
##   flicker; they grow [constant LIFT] m outward from the mesh center.
## Pure apart from replacing the meshes of the passed node.

## How far the pole stays behind a plate face (m).
const INSET := 0.02
## Offset of decals and neon parts off their base faces (m).
const LIFT := 0.004
## Name part of emissive materials (letters, rims, bands).
const NEON := "neon"
## Surfaces starting below this height (m) are the pole.
const GROUND := 0.01
## Surfaces thinner than this (m) count as flat decals.
const FLAT := 0.001
## Optional per-vertex array columns a gap quad has to extend.
const EXTRA_COLUMNS: Array[int] = [
	Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR
]


## Whether [prop] is a sign with a pole and a plate.
static func is_sign(prop: String) -> bool:
	return prop.begins_with("schild_") or prop == "strassenschild"


## Repairs all meshes below [root] (GLB instance of furniture [prop]).
static func apply(root: Node, prop: String) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh is ArrayMesh:
			mi.mesh = fixed(mi.mesh as ArrayMesh, is_sign(prop))


## Copy of [mesh] with pole, plate gap, decals and neon parts repaired.
static func fixed(mesh: ArrayMesh, sign: bool) -> ArrayMesh:
	var boxes: Array[AABB] = []
	for s: int in mesh.get_surface_count():
		boxes.append(_box(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]))
	if boxes.is_empty():
		return mesh
	var whole := boxes[0]
	for b: AABB in boxes:
		whole = whole.merge(b)
	var mid := whole.get_center()
	var pole := _pole(mesh, boxes) if sign else -1
	var span := _pole_range(mesh, boxes, pole)
	var column := _column(mesh, boxes, pole)
	var out := ArrayMesh.new()
	for s: int in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var neon := _is_neon(mesh, s)
		var decal := pole >= 0 and s != pole and boxes[s].size.z < FLAT
		for i: int in verts.size():
			var v := verts[i]
			if s == pole:
				v.z = clampf(v.z, span.x, span.y)
			elif decal:
				v.z += signf(v.z - mid.z) * LIFT
			elif neon:
				v.x += _away(v.x, mid.x)
				v.z += _away(v.z, mid.z)
			verts[i] = v
		arrays[Mesh.ARRAY_VERTEX] = verts
		if pole >= 0 and s != pole and not neon and column.x < column.y:
			_fill_gap(arrays, _box(verts), boxes[pole], column, decal)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, mesh.surface_get_material(s))
		out.surface_set_name(s, mesh.surface_get_name(s))
	return out


## The pole surface: non-neon, reaching the ground; -1 = none.
static func _pole(mesh: ArrayMesh, boxes: Array[AABB]) -> int:
	for s: int in boxes.size():
		if not _is_neon(mesh, s) and boxes[s].position.y < GROUND:
			return s
	return -1


## The plates: union of the non-neon surfaces with depth (not pole, not decal).
static func _plates(mesh: ArrayMesh, boxes: Array[AABB], pole: int) -> AABB:
	var out := AABB()
	var first := true
	for s: int in boxes.size():
		if s != pole and not _is_neon(mesh, s) and boxes[s].size.z >= FLAT:
			out = boxes[s] if first else out.merge(boxes[s])
			first = false
	return out


## Allowed z range (x = min, y = max) of the pole vertices: behind every plate face
## the pole crosses (front; back only for two-sided plates).
static func _pole_range(mesh: ArrayMesh, boxes: Array[AABB], pole: int) -> Vector2:
	if pole < 0:
		return Vector2(-INF, INF)
	var plates := _plates(mesh, boxes, pole)
	if plates.size == Vector3.ZERO:
		return Vector2(-INF, INF)
	var mid := boxes[pole].get_center().z
	var lo := plates.position.z
	var hi := plates.end.z
	return Vector2(lo + INSET if lo < mid else -INF, hi - INSET if hi > mid else INF)


## x range (x = min, y = max) of the pole column, from the pole vertices below the plates.
static func _column(mesh: ArrayMesh, boxes: Array[AABB], pole: int) -> Vector2:
	var out := Vector2(INF, -INF)
	if pole < 0:
		return out
	var floor_y := _plates(mesh, boxes, pole).position.y
	var verts: PackedVector3Array = mesh.surface_get_arrays(pole)[Mesh.ARRAY_VERTEX]
	for v: Vector3 in verts:
		if v.y < floor_y - FLAT:
			out = Vector2(minf(out.x, v.x), maxf(out.y, v.x))
	return out


## Closes the plate gap of the pole [column] with quads on the plate's front face
## (and back face for two-sided plates); [plate] = box of the surface.
static func _fill_gap(arrays: Array, plate: AABB, pole: AABB, column: Vector2, decal: bool) -> void:
	var y0 := plate.position.y
	var y1 := minf(plate.end.y, pole.end.y)
	if y0 >= y1:
		return
	var rect := Rect2(column.x, y0, column.y - column.x, y1 - y0)
	_add_quad(arrays, rect, plate.position.z, Vector3.FORWARD)
	if not decal and plate.end.z > pole.get_center().z:
		_add_quad(arrays, rect, plate.end.z, Vector3.BACK)


## Appends a quad ([rect] in xy at depth [z], facing [normal]) to a surface's
## arrays, extending every array column the surface has.
static func _add_quad(arrays: Array, rect: Rect2, z: float, normal: Vector3) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var base := verts.size()
	var a := rect.position
	var b := rect.end
	verts.append_array(
		[Vector3(a.x, a.y, z), Vector3(b.x, a.y, z), Vector3(b.x, b.y, z), Vector3(a.x, b.y, z)]
	)
	arrays[Mesh.ARRAY_VERTEX] = verts
	if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		n.append_array([normal, normal, normal, normal])
		arrays[Mesh.ARRAY_NORMAL] = n
	for col: int in EXTRA_COLUMNS:
		_repeat_last(arrays, col)
	# Godot's front faces wind clockwise as seen by the viewer.
	var tris := [0, 1, 2, 0, 2, 3] if normal.z < 0.0 else [0, 2, 1, 0, 3, 2]
	if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t: int in tris:
			idx.append(base + t)
		arrays[Mesh.ARRAY_INDEX] = idx


## Extends an optional array column by 4 copies of its last vertex entry
## (tangents: 4 floats per vertex).
static func _repeat_last(arrays: Array, col: int) -> void:
	var data: Variant = arrays[col]
	if data == null or data.size() == 0:
		return
	var per := 4 if col == Mesh.ARRAY_TANGENT else 1
	var size: int = data.size()
	for _i: int in 4:
		for k: int in per:
			data.append(data[size - per + k])
	arrays[col] = data


## Outward shift of one coordinate away from [mid].
static func _away(v: float, mid: float) -> float:
	return signf(v - mid) * LIFT if absf(v - mid) > FLAT else 0.0


static func _is_neon(mesh: ArrayMesh, s: int) -> bool:
	var mat := mesh.surface_get_material(s)
	var name := mesh.surface_get_name(s) + (mat.resource_name if mat != null else "")
	return name.contains(NEON)


static func _box(verts: PackedVector3Array) -> AABB:
	var box := AABB(verts[0], Vector3.ZERO)
	for v: Vector3 in verts:
		box = box.expand(v)
	return box
