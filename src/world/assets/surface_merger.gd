class_name SurfaceMerger
extends RefCounted
## Merges all surfaces of a building's near mesh into one (one draw call per
## model and cell instead of 2–13). The emission strength sits in the vertex alpha
## (energy / ENERGY_SCALE); the main surface has alpha 0.

const ENERGY_SCALE := 4.0
const SHADER_PATH := "res://src/world/assets/building_merged.gdshader"

static var _material: ShaderMaterial


## Returns [mesh] as a single surface; unchanged if a material doesn't fit
## (texture, foreign type) or only one surface exists.
static func merge(mesh: ArrayMesh) -> ArrayMesh:
	if mesh.get_surface_count() < 2:
		return mesh
	var out := {
		ArrayMesh.ARRAY_VERTEX: PackedVector3Array(),
		ArrayMesh.ARRAY_NORMAL: PackedVector3Array(),
		ArrayMesh.ARRAY_COLOR: PackedColorArray(),
		ArrayMesh.ARRAY_INDEX: PackedInt32Array(),
	}
	for i: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or mat.albedo_texture != null:
			return mesh
		_append(out, mesh.surface_get_arrays(i), mat)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	for k: int in out:
		arrays[k] = out[k]
	var merged := ArrayMesh.new()
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	merged.surface_set_material(0, material())
	return merged


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER_PATH) as Shader
		_material.set_shader_parameter("energy_scale", ENERGY_SCALE)
	return _material


static func _append(out: Dictionary, a: Array, mat: StandardMaterial3D) -> void:
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var all_v: PackedVector3Array = out[ArrayMesh.ARRAY_VERTEX]
	var base := all_v.size()
	all_v.append_array(verts)
	var all_n: PackedVector3Array = out[ArrayMesh.ARRAY_NORMAL]
	all_n.append_array(a[Mesh.ARRAY_NORMAL])
	var cols: PackedColorArray = out[ArrayMesh.ARRAY_COLOR]
	if a[Mesh.ARRAY_COLOR] != null and mat.vertex_color_use_as_albedo:
		var src: PackedColorArray = a[Mesh.ARRAY_COLOR]
		for c: Color in src:
			cols.append(Color(c.r, c.g, c.b, 0.0))
	else:
		var energy := mat.emission_energy_multiplier if mat.emission_enabled else 0.0
		var col := Color(mat.albedo_color, energy / ENERGY_SCALE)
		for i: int in verts.size():
			cols.append(col)
	var idx: PackedInt32Array = out[ArrayMesh.ARRAY_INDEX]
	var src_idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for j: int in src_idx:
		idx.append(j + base)
	out[ArrayMesh.ARRAY_VERTEX] = all_v
	out[ArrayMesh.ARRAY_NORMAL] = all_n
	out[ArrayMesh.ARRAY_COLOR] = cols
	out[ArrayMesh.ARRAY_INDEX] = idx
