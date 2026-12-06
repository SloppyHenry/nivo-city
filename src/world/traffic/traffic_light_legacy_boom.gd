class_name TrafficLightLegacyBoom
extends RefCounted
## Transition for the first traffic light model: there the arm runs
## along the facing (local -Z) and the origin lies between pole and
## signal head. Mounting expects: origin at the pole base, arm along
## [b]+X[/b], display side -Z. This class reshapes housing and lamp offsets
## accordingly. A model with the root extra `ausleger_achse = "+x"` doesn't
## need this; then this file can go.

## Root extra of a model that already meets the mounting rule.
const AXIS_KEY := &"ausleger_achse"
const AXIS_VALUE := "+x"
## Pole center in the old model.
const OLD_MAST := Vector3(0.025, 0.0, 1.475)
## Center of the signal head at the end of the arm in the old model.
const OLD_HEAD := Vector3(0.025, 0.0, -1.525)
## From this height triangles belong to the arm or head (pole top: up to 3.95 m).
const ARM_MIN_Y := 3.99
## Up to this z a high triangle belongs to the signal head at the end.
const HEAD_MAX_Z := -1.35

## Where a triangle moves.
enum Part { POLE, ARM, HEAD }


## Whether the GLB instance still needs reshaping.
static func needed(root: Node3D) -> bool:
	return str(GlbMeta.extras(root).get(AXIS_KEY, "")) != AXIS_VALUE


## New position of a point in part [part].
static func move(v: Vector3, part: Part) -> Vector3:
	match part:
		Part.HEAD:
			return v - OLD_HEAD + Vector3(TrafficLayout.ARM_LENGTH, 0.0, 0.0)
		Part.ARM:
			return _turn(v - OLD_MAST)
		_:
			return v - OLD_MAST


## The reshaped housing: same surfaces and materials.
static func adapt_mesh(mesh: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s: int in mesh.get_surface_count():
		var arrays := _adapt_surface(mesh.surface_get_arrays(s))
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


## Quarter circle around the pole: local -Z becomes +X.
static func _turn(v: Vector3) -> Vector3:
	return Vector3(-v.z, v.y, v.x)


## Part of a triangle from its three corners.
static func _part_of(a: Vector3, b: Vector3, c: Vector3) -> Part:
	if minf(a.y, minf(b.y, c.y)) < ARM_MIN_Y:
		return Part.POLE
	if maxf(a.z, maxf(b.z, c.z)) <= HEAD_MAX_Z:
		return Part.HEAD
	return Part.ARM


## Move every corner according to the part of its triangle; the faces of the
## voxel meshes share no corners across parts (own normals).
static func _adapt_surface(arrays: Array) -> Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var parts := PackedInt32Array()
	parts.resize(verts.size())
	for t: int in range(0, index.size(), 3):
		var part := _part_of(verts[index[t]], verts[index[t + 1]], verts[index[t + 2]])
		for j: int in 3:
			parts[index[t + j]] = part
	for i: int in verts.size():
		verts[i] = move(verts[i], parts[i] as Part)
		if parts[i] == Part.ARM:
			normals[i] = _turn(normals[i])
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	return arrays
