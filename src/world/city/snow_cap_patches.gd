class_name SnowCapPatches
extends RefCounted
## Which upward faces of a plant carry snow. Crowns and bushes are cut into many small faces
## (leaf shades, blossoms), so not the single triangle counts but the patch of touching ones:
## a crown gets one closed cushion, single petals and blades stay bare. Pure.

## Patches of small triangles need at least this area (m²).
const MIN_PATCH := 0.05


## The triangles of [param tris] in patches that are big enough: with one triangle of at
## least [param min_area] or [constant MIN_PATCH] altogether.
static func solid(tris: PackedVector3Array, min_area: float) -> PackedVector3Array:
	var ids := {}
	var parent := PackedInt32Array()
	var corner := PackedInt32Array()
	corner.resize(tris.size())
	for i: int in tris.size():
		var key := Vector3i((tris[i] / SnowCaps.SNAP).round())
		if not ids.has(key):
			ids[key] = parent.size()
			parent.append(parent.size())
		corner[i] = ids[key]
	for i: int in range(0, tris.size(), 3):
		var a := _root(parent, corner[i])
		parent[_root(parent, corner[i + 1])] = a
		parent[_root(parent, corner[i + 2])] = a
	var area := {}
	for i: int in range(0, tris.size(), 3):
		var one := (tris[i + 1] - tris[i]).cross(tris[i + 2] - tris[i]).length() * 0.5
		var root := _root(parent, corner[i])
		area[root] = float(area.get(root, 0.0)) + (MIN_PATCH if one >= min_area else one)
	var out := PackedVector3Array()
	for i: int in range(0, tris.size(), 3):
		if float(area[_root(parent, corner[i])]) >= MIN_PATCH:
			out.append_array([tris[i], tris[i + 1], tris[i + 2]])
	return out


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i
