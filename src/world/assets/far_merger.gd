class_name FarMerger
extends RefCounted
## Merges a building's far mesh: all untextured surfaces and the first
## textured one (facade) become one surface, so one draw call per model and cell instead of 2–5.
## Per vertex: color, emission strength in alpha, kind in UV2.x. Further surfaces stay separate.

const SHADER_PATH := "res://src/world/assets/building_far.gdshader"
## Art je Vertex: Farbe linear (Scheitelfarbe), texturiert, Farbe sRGB (Materialfarbe).
const KIND_LINEAR := 0.0
const KIND_TEXTURE := 1.0
const KIND_SRGB := 2.0


## Returns [mesh] with merged surfaces; unchanged if there is nothing to gain.
static func merge(mesh: ArrayMesh) -> ArrayMesh:
	var take: Array[int] = []
	var facade: StandardMaterial3D = null
	for i: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or not _mergeable(mat):
			continue
		if mat.albedo_texture != null:
			if facade != null:
				continue
			facade = mat
		take.append(i)
	if take.size() < 2:
		return mesh
	var out := _empty()
	for i: int in take:
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		_append(out, mesh.surface_get_arrays(i), mat)
	var merged := ArrayMesh.new()
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays(out))
	merged.surface_set_material(0, material(facade))
	for i: int in mesh.get_surface_count():
		if take.has(i):
			continue
		merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(i))
		merged.surface_set_material(merged.get_surface_count() - 1, mesh.surface_get_material(i))
	return merged


## Material of the merged surface; [facade] provides the textures (null = none).
static func material(facade: StandardMaterial3D) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = load(SHADER_PATH) as Shader
	out.set_shader_parameter("energy_scale", SurfaceMerger.ENERGY_SCALE)
	out.set_shader_parameter("home_window", NeonPalette.WINDOW_HOME[0])
	if facade != null:
		out.set_shader_parameter("albedo_tex", facade.albedo_texture)
		out.set_shader_parameter("emission_tex", facade.emission_texture)
	return out


## Only materials the shader can reproduce exactly.
static func _mergeable(mat: StandardMaterial3D) -> bool:
	if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return false
	if mat.albedo_texture != null:
		return (
			mat.emission_enabled
			and mat.emission_texture != null
			and mat.albedo_color == Color.WHITE
			and mat.emission == Color.WHITE
			and mat.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY
		)
	return not mat.emission_enabled or mat.emission.is_equal_approx(mat.albedo_color)


static func _empty() -> Dictionary:
	return {
		Mesh.ARRAY_VERTEX: PackedVector3Array(),
		Mesh.ARRAY_NORMAL: PackedVector3Array(),
		Mesh.ARRAY_COLOR: PackedColorArray(),
		Mesh.ARRAY_TEX_UV: PackedVector2Array(),
		Mesh.ARRAY_TEX_UV2: PackedVector2Array(),
		Mesh.ARRAY_INDEX: PackedInt32Array(),
	}


static func _arrays(out: Dictionary) -> Array:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	for k: int in out:
		arrays[k] = out[k]
	return arrays


static func _append(out: Dictionary, a: Array, mat: StandardMaterial3D) -> void:
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var all_v: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	var base := all_v.size()
	all_v.append_array(verts)
	out[Mesh.ARRAY_VERTEX] = all_v
	var all_n: PackedVector3Array = out[Mesh.ARRAY_NORMAL]
	all_n.append_array(a[Mesh.ARRAY_NORMAL])
	out[Mesh.ARRAY_NORMAL] = all_n
	var textured := mat.albedo_texture != null
	var painted := not textured and mat.vertex_color_use_as_albedo and a[Mesh.ARRAY_COLOR] != null
	var kind := KIND_TEXTURE if textured else (KIND_LINEAR if painted else KIND_SRGB)
	var energy := mat.emission_energy_multiplier if mat.emission_enabled else 0.0
	var alpha := energy / SurfaceMerger.ENERGY_SCALE
	var cols: PackedColorArray = out[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = out[Mesh.ARRAY_TEX_UV]
	var kinds: PackedVector2Array = out[Mesh.ARRAY_TEX_UV2]
	var src_uv: Variant = a[Mesh.ARRAY_TEX_UV]
	for i: int in verts.size():
		var c: Color = (a[Mesh.ARRAY_COLOR] as PackedColorArray)[i] if painted else mat.albedo_color
		cols.append(Color(c.r, c.g, c.b, alpha))
		uvs.append((src_uv as PackedVector2Array)[i] if textured else Vector2.ZERO)
		kinds.append(Vector2(kind, 0.0))
	out[Mesh.ARRAY_COLOR] = cols
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_TEX_UV2] = kinds
	var idx: PackedInt32Array = out[Mesh.ARRAY_INDEX]
	var src_idx: Variant = a[Mesh.ARRAY_INDEX]
	if src_idx == null or (src_idx as PackedInt32Array).is_empty():
		for i: int in verts.size():
			idx.append(base + i)
	else:
		for j: int in src_idx as PackedInt32Array:
			idx.append(j + base)
	out[Mesh.ARRAY_INDEX] = idx
