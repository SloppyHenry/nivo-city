class_name MeshStages
extends RefCounted
## Coarser stages for voxel models. Their many small steps give the engine's simplifier nothing to
## join: a house of 4000 triangles kept all of them at any distance, on a few pixels. Here the
## corners move to a grid that is finer than a pixel where the stage shows, and all steps
## narrower than the grid go (`mesh_stages/snap.rs`). Neon keeps its shape: a line thinner than
## the grid would go out.

const NATIVE := &"MeshStagesNative"
## Grids (m) for the far stages of buildings, shown where a pixel covers at least as much.
const FAR: PackedFloat32Array = [1.5, 3.0]
## Grids (m) for the full models, from the pavement in front of them on. Some models have no far
## stage and show the full one at any distance.
const NEAR: PackedFloat32Array = [0.1, 0.45, 1.5]
## Grids (m) for the far stages of plants, which are only a few metres tall and begin sooner.
const PLANT: PackedFloat32Array = [0.5, 1.0, 2.0]
## A stage is worth it if it has at most this share of the triangles of the finer one.
const WORTH := 0.8
## Emission strength from which a surface is neon (as in the far shader).
const NEON := 1.5


## The surfaces of [param tool] with its own stages and those of the grids [param steps].
static func mesh(tool: ImporterMesh, steps: PackedFloat32Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s: int in tool.get_surface_count():
		var arrays := tool.get_surface_arrays(s)
		var stages := {}
		for i: int in tool.get_surface_lod_count(s):
			stages[tool.get_surface_lod_size(s, i)] = tool.get_surface_lod_indices(s, i)
		var mat := tool.get_surface_material(s) as ShaderMaterial
		if mat != null and ClassDB.class_exists(NATIVE):
			var fixed := _neon(arrays, mat)
			for step: float in steps:
				stages[step] = _add(arrays, fixed, step, _least(arrays, stages, step) * WORTH)
		var last := _least(arrays, stages, 0.0)
		var worth := {}
		var errors := stages.keys()
		errors.sort()
		for error: float in errors:
			var index: PackedInt32Array = stages[error]
			if not index.is_empty() and index.size() <= last * WORTH:
				worth[error] = index
				last = index.size()
		out.add_surface_from_arrays(tool.get_surface_primitive_type(s), arrays, [], worth)
		out.surface_set_material(s, tool.get_surface_material(s))
		out.surface_set_name(s, tool.get_surface_name(s))
	return out


## Indices of the coarsest of [param stages] with an error up to [param error].
static func _least(arrays: Array, stages: Dictionary, error: float) -> int:
	var out := (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
	for e: float in stages:
		var size := (stages[e] as PackedInt32Array).size()
		if e <= error and size > 0:
			out = mini(out, size)
	return out


## Adds the corners of the stage on the grid [param step] to [param arrays]; its index list, empty
## with more than [param most] indices.
static func _add(
	arrays: Array, fixed: PackedByteArray, step: float, most: float
) -> PackedInt32Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var count := points.size()
	var got: Dictionary = ClassDB.class_call_static(
		NATIVE, &"snap", points, arrays[Mesh.ARRAY_INDEX], fixed, step
	)
	var index: PackedInt32Array = got["index"]
	if index.size() > most:
		return PackedInt32Array()
	for slot: int in Mesh.ARRAY_INDEX:
		if arrays[slot] == null:
			continue
		if slot == Mesh.ARRAY_VERTEX:
			arrays[slot] = points + (got["points"] as PackedVector3Array)
		else:
			var more: Variant = ClassDB.class_call_static(
				NATIVE, &"pick", arrays[slot], got["from"], count
			)
			arrays[slot] = arrays[slot] + more
	for i: int in index.size():
		index[i] += count
	return index


## Marks the corners of neon in a surface that keeps the strength of its light in the alpha
## ([SurfaceMerger], [FarMerger]); empty for others.
static func _neon(arrays: Array, mat: ShaderMaterial) -> PackedByteArray:
	var out := PackedByteArray()
	var merged := [SurfaceMerger.SHADER_PATH, FarMerger.SHADER_PATH]
	if arrays[Mesh.ARRAY_COLOR] == null or not merged.has(mat.shader.resource_path):
		return out
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	out.resize(colors.size())
	for i: int in colors.size():
		out[i] = int(colors[i].a * SurfaceMerger.ENERGY_SCALE >= NEON)
	return out
