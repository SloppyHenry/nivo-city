class_name LighthouseShaft
extends RefCounted
## The shell of the lighthouse has closed plates across its tower, where the stairs wind up:
## two of them go, the two of the gallery keep their ring around the watch room. For the shell
## as one sees and touches it from inside ([InteriorModel]); outside nothing changes.

const KEY := HarbourModels.LIGHTHOUSE
## Slices of the model with plates that go.
const PLATES: Array[AABB] = [
	AABB(Vector3(0.7, 10.7, -3.3), Vector3(5.6, 0.1, 5.6)),
	AABB(Vector3(0.7, 14.2, -3.3), Vector3(5.6, 0.1, 5.6)),
]
## Heights of the gallery (underside, floor), middle and radius of the opening (x, z).
const GALLERY: Array[float] = [17.73, 18.27]
const MIDDLE := Vector2(3.5, -0.5)
const RADIUS := 1.95
const FLAT := 0.02
const CORNERS := 24


## Opens [param shell] ([method InteriorMesh.surfaces]) of the house [param key].
static func open(key: String, shell: Array) -> Array:
	if key != KEY:
		return shell
	for surf: Array in shell:
		for plate: AABB in PLATES:
			surf[0] = InteriorSliceRust.clear(surf[0], plate)
		surf[0] = _pierced(surf[0])
	return shell


## [param arrays] with a round hole in the plates of the gallery.
static func _pierced(arrays: Array) -> Array:
	var verts := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var count := verts.size()
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	var more := {}
	for t: int in range(0, idx.size(), 3):
		var tri := PackedVector3Array([verts[idx[t]], verts[idx[t + 1]], verts[idx[t + 2]]])
		if _on_gallery(tri) and HarbourMesh.meets(tri, [_hole()]):
			more[idx[t]] = _outside(tri)
		else:
			keep.append_array(idx.slice(t, t + 3))
	if more.is_empty():
		return arrays
	var out := arrays.duplicate()
	var at := count
	var from := PackedInt32Array()
	for first: int in more:
		for p: Vector3 in more[first] as PackedVector3Array:
			verts.append(p)
			from.append(first)
			keep.append(at)
			at += 1
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_INDEX] = keep
	for kind: int in out.size():
		if kind not in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_INDEX] and out[kind] != null:
			out[kind] = _copied(out[kind], count, from)
	return out


## [param values] (of [param count] vertices) with those of the vertices [param from] again.
static func _copied(values: Variant, count: int, from: PackedInt32Array) -> Variant:
	var out: Variant = values.duplicate()
	var each: int = values.size() / count
	for i: int in from:
		out.append_array(values.slice(i * each, (i + 1) * each))
	return out


## Pieces of [param tri] outside of the hole, wound like it.
static func _outside(tri: PackedVector3Array) -> PackedVector3Array:
	var out := HarbourMesh.cut_triangles(tri, [_hole()])
	var up := (tri[1] - tri[0]).cross(tri[2] - tri[0]).y
	for t: int in range(0, out.size(), 3):
		if (out[t + 1] - out[t]).cross(out[t + 2] - out[t]).y * up < 0.0:
			var b := out[t + 1]
			out[t + 1] = out[t + 2]
			out[t + 2] = b
	return out


static func _on_gallery(tri: PackedVector3Array) -> bool:
	for y: float in GALLERY:
		if _all_at(tri, y):
			return true
	return false


static func _all_at(tri: PackedVector3Array, y: float) -> bool:
	return absf(tri[0].y - y) < FLAT and absf(tri[1].y - y) < FLAT and absf(tri[2].y - y) < FLAT


static func _hole() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in CORNERS:
		out.append(MIDDLE + Vector2.from_angle(TAU * i / CORNERS) * RADIUS)
	return out
