class_name InteriorBoxes
extends RefCounted
## Triangles of axis aligned boxes, for generated interiors and furniture.
## Thread-safe.

## Corners by bits (x, y, z), faces counter-clockwise seen from outside.
const QUADS: Array = [
	[0, 4, 6, 2], [1, 3, 7, 5], [0, 1, 5, 4], [2, 6, 7, 3], [0, 2, 3, 1], [4, 5, 7, 6]
]
const NORMALS: Array[Vector3] = [
	Vector3.LEFT, Vector3.RIGHT, Vector3.DOWN, Vector3.UP, Vector3.FORWARD, Vector3.BACK
]


static func faces(lo: Vector3, hi: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var normals := PackedVector3Array()
	add(lo, hi, out, normals)
	return out


## Appends the 12 triangles of the box to [verts] and their normals (clockwise
## front faces, as Godot draws them).
static func add(
	lo: Vector3, hi: Vector3, verts: PackedVector3Array, normals: PackedVector3Array
) -> void:
	var size := hi - lo
	for f: int in QUADS.size():
		var q: Array = QUADS[f]
		for i: int in [0, 2, 1, 0, 3, 2]:
			var c: int = q[i]
			verts.append(lo + size * Vector3(c & 1, (c >> 1) & 1, (c >> 2) & 1))
			normals.append(NORMALS[f])


## Thin slab at height [param y] over the footprint of [param bounds].
static func lid(bounds: AABB, y: float) -> PackedVector3Array:
	return faces(
		Vector3(bounds.position.x, y, bounds.position.z),
		Vector3(bounds.end.x, y + 0.2, bounds.end.z)
	)
