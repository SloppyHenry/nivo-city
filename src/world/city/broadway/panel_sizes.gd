class_name PanelSizes
extends RefCounted
## Width and height (m) of the screen panels of a mesh surface: how many metres one step of UV
## covers, averaged over the area of each panel. Panel number = UV2.x.


## Panel number -> Vector2(width, height) for surface [param s] of [param mesh].
static func of(mesh: Mesh, s: int) -> Dictionary:
	var arrays := mesh.surface_get_arrays(s)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var ids := PackedVector2Array()
	if arrays[Mesh.ARRAY_TEX_UV2] != null:
		ids = arrays[Mesh.ARRAY_TEX_UV2]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var sums := {}
	for i: int in range(0, index.size(), 3):
		var at := index[i]
		var step := _step(verts, uvs, at, index[i + 1], index[i + 2])
		if step.z <= 0.0:
			continue
		var id := roundi(ids[at].x) if not ids.is_empty() else 0
		var sum: Vector3 = sums.get(id, Vector3.ZERO)
		sums[id] = sum + Vector3(step.x * step.z, step.y * step.z, step.z)
	var out := {}
	for id: int in sums:
		out[id] = Vector2(sums[id].x, sums[id].y) / sums[id].z
	return out


## Metres per unit of u and v in one triangle, z = its area; z = 0 without a usable UV.
static func _step(
	verts: PackedVector3Array, uvs: PackedVector2Array, a: int, b: int, c: int
) -> Vector3:
	var e1 := verts[b] - verts[a]
	var e2 := verts[c] - verts[a]
	var t1 := uvs[b] - uvs[a]
	var t2 := uvs[c] - uvs[a]
	var det := t1.cross(t2)
	if absf(det) < 1e-9:
		return Vector3.ZERO
	var along_u := (e1 * t2.y - e2 * t1.y) / det
	var along_v := (e2 * t1.x - e1 * t2.x) / det
	return Vector3(along_u.length(), along_v.length(), e1.cross(e2).length() * 0.5)
