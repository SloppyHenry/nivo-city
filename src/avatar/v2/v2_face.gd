class_name V2Face
extends RefCounted
## Expression face for V2 monitor heads: the baked neon pixel face ("neon" surface) is hidden
## and a flat quad with the atlas surface "bildschirm" is put over it, so [MonitorFace] can
## show any expression, blink and talk. The head GLBs have no usable screen UVs, hence the quad.

## Pixel aspect of an atlas cell (16 × 12).
const ASPECT := 4.0 / 3.0
## Slightly larger than the baked face, but never wider than this share of the screen.
const GROW := 1.15
const SCREEN_SHARE := 0.92
## Distance in front of the baked face (head-local m).
const LIFT := 0.003
const CELLS := Vector2(6.0, 4.0)

static var _hidden: StandardMaterial3D


## Hides the baked face of [param head] and returns the new face quad (null without one).
static func attach(head: Node) -> MeshInstance3D:
	for n: Node in head.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var neon := _surface(mi, "neon")
		if neon < 0:
			continue
		var face := _bounds(mi.mesh, neon)
		var screen_i := _surface(mi, "bildschirm")
		var screen := _bounds(mi.mesh, screen_i) if screen_i >= 0 else face
		mi.set_surface_override_material(neon, _invisible())
		var quad := MeshInstance3D.new()
		quad.name = "Gesicht"
		quad.mesh = _quad(_size(face.size, screen.size))
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var c := face.get_center()
		quad.position = Vector3(c.x, c.y, face.end.z + LIFT)
		mi.add_child(quad)
		return quad
	return null


## Face size: 4:3, covering the baked face, inside the screen.
static func _size(face: Vector3, screen: Vector3) -> Vector2:
	var w := maxf(face.x, face.y * ASPECT) * GROW
	w = minf(w, minf(screen.x, screen.y * ASPECT) * SCREEN_SHARE)
	return Vector2(w, w / ASPECT)


static func _quad(size: Vector2) -> ArrayMesh:
	var h := size / 2.0
	var verts := PackedVector3Array(
		[Vector3(-h.x, h.y, 0), Vector3(h.x, h.y, 0), Vector3(h.x, -h.y, 0), Vector3(-h.x, -h.y, 0)]
	)
	# The shader reads the cell from UV inside the first atlas cell.
	var cell := Vector2.ONE / CELLS
	var uvs := PackedVector2Array([Vector2.ZERO, Vector2(cell.x, 0), cell, Vector2(0, cell.y)])
	var normals := PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_name(0, "bildschirm")
	return mesh


static func _surface(mi: MeshInstance3D, wanted: String) -> int:
	if mi == null or mi.mesh == null:
		return -1
	for i: int in mi.mesh.get_surface_count():
		if V2Materials._surface_name(mi.mesh, i) == wanted:
			return i
	return -1


static func _bounds(mesh: Mesh, surface: int) -> AABB:
	var verts: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	var box := AABB(verts[0], Vector3.ZERO)
	for p: Vector3 in verts:
		box = box.expand(p)
	return box


static func _invisible() -> StandardMaterial3D:
	if _hidden == null:
		_hidden = StandardMaterial3D.new()
		_hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hidden.albedo_color = Color(0, 0, 0, 0)
		_hidden.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _hidden
