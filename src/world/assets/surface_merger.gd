class_name SurfaceMerger
extends RefCounted
## Merges all surfaces of a building's near mesh into one (one draw call per
## model and cell instead of 2–13). The emission strength sits in the vertex alpha
## (energy / ENERGY_SCALE); plain walls have 0.

const ENERGY_SCALE := 4.0
const SHADER_PATH := "res://src/world/assets/building_merged.gdshader"

## Panes of a shop at street level carry this strength: behind them the shader shows a room.
const SHOP_ENERGY := 0.9
const SHOP_NEXT := 0.8
## Panes up to here belong to the shop (m).
const SHOP_TOP := 3.2

static var _material: ShaderMaterial


## Returns [mesh] as a single surface; unchanged if a material doesn't fit
## (texture, foreign type) or only one surface exists. Clear glass
## ([method PropModels.is_clear_glass]), video screens ([BroadwayScreens])
## and tiled pictures ([SurfaceRelief]) stay surfaces of their own.
## With [param tiled] the plain surface brings the tiles of its walls in the UVs ([FacadeTiles]),
## with [param rooms] ([ShopRooms]) one looks through their panes at street level into a shop,
## with [param guests] into a bar or restaurant.
static func merge(
	mesh: ArrayMesh, tiled := false, rooms: Array[Rect2] = [], guests := false
) -> ArrayMesh:
	if mesh.get_surface_count() < 2:
		return mesh
	var out := {
		ArrayMesh.ARRAY_VERTEX: PackedVector3Array(),
		ArrayMesh.ARRAY_NORMAL: PackedVector3Array(),
		ArrayMesh.ARRAY_COLOR: PackedColorArray(),
		ArrayMesh.ARRAY_INDEX: PackedInt32Array(),
	}
	if tiled:
		out[ArrayMesh.ARRAY_TEX_UV] = PackedVector2Array()
	var own: Array[int] = []
	for i: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		var screen := mat != null and BroadwayScreens.is_animated(mat.resource_name)
		if screen or PropModels.is_clear_glass(mat) or SurfaceRelief.is_tiled(mat):
			own.append(i)
			continue
		var std := mat as StandardMaterial3D
		if mat != GlbFlattener.plain_material() and (std == null or std.albedo_texture != null):
			return mesh
		_append(out, mesh.surface_get_arrays(i), std, _panes(std, rooms, guests))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	for k: int in out:
		arrays[k] = out[k]
	var merged := ArrayMesh.new()
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	merged.surface_set_material(0, material())
	for i: int in own:
		merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(i))
		merged.surface_set_material(merged.get_surface_count() - 1, mesh.surface_get_material(i))
	return merged


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER_PATH) as Shader
		_material.set_shader_parameter("energy_scale", ENERGY_SCALE)
		_material.set_shader_parameter("shop_warm", NeonPalette.LAMP_WARM)
		_material.set_shader_parameter("shop_wood", NeonPalette.TREE_TRUNK)
		_material.set_shader_parameter("entrance_warm", NeonPalette.LAMP_WARM)
		FacadeTiles.dress(_material)
		ShopPictures.dress(_material)
	return _material


## Meshes from the disk cache bring copies of the material: back to the shared one.
static func share_material(mesh: ArrayMesh) -> void:
	for i: int in mesh.get_surface_count() if mesh != null else 0:
		var mat := mesh.surface_get_material(i) as ShaderMaterial
		if mat != null and mat != _material and mat.shader.resource_path == SHADER_PATH:
			mesh.surface_set_material(i, material())


## The shop panes among the faces with [param mat]: their rooms and their color, whose red tells the
## shader what to show; empty for all other materials.
static func _panes(mat: StandardMaterial3D, rooms: Array[Rect2], guests: bool) -> Dictionary:
	if mat == null or not mat.emission_enabled or not mat.resource_name.contains(WindowGlow.NAME):
		return {}
	var color := Color(1.0 if guests else 0.0, 0.0, 0.0, SHOP_ENERGY / ENERGY_SCALE)
	return {} if rooms.is_empty() else {"rooms": rooms, "color": color}


## Appends a surface; [param mat] null = the plain surface with its colors per vertex. Vertices
## in the rooms of [param panes] ([method _panes]) become panes of a shop.
static func _append(out: Dictionary, a: Array, mat: StandardMaterial3D, panes: Dictionary) -> void:
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var all_v: PackedVector3Array = out[ArrayMesh.ARRAY_VERTEX]
	var base := all_v.size()
	all_v.append_array(verts)
	var all_n: PackedVector3Array = out[ArrayMesh.ARRAY_NORMAL]
	all_n.append_array(a[Mesh.ARRAY_NORMAL])
	if out.has(ArrayMesh.ARRAY_TEX_UV):
		var uvs: PackedVector2Array = out[ArrayMesh.ARRAY_TEX_UV]
		if mat == null and a[Mesh.ARRAY_TEX_UV] != null:
			uvs.append_array(a[Mesh.ARRAY_TEX_UV])
		uvs.resize(all_v.size())
		out[ArrayMesh.ARRAY_TEX_UV] = uvs
	var cols: PackedColorArray = out[ArrayMesh.ARRAY_COLOR]
	var lit: bool = mat != null and mat.emission_enabled
	var painted: bool = mat == null or mat.vertex_color_use_as_albedo
	if a[Mesh.ARRAY_COLOR] != null and painted and not lit:
		var src: PackedColorArray = a[Mesh.ARRAY_COLOR]
		for c: Color in src:
			cols.append(Color(c.r, c.g, c.b, 0.0))
	else:
		var energy := mat.emission_energy_multiplier if lit else 0.0
		# Vertex colors reach the shader as they are: glow needs linear values to stay saturated.
		var tone := mat.emission.srgb_to_linear() if lit else mat.albedo_color
		if absf(energy - SHOP_ENERGY) < 0.05:
			energy = SHOP_NEXT
		var col := Color(tone, energy / ENERGY_SCALE)
		var rooms: Array[Rect2] = []
		rooms.assign(panes.get("rooms", []))
		for v: Vector3 in verts:
			var shop := v.y < SHOP_TOP and ShopRooms.contains(rooms, v)
			cols.append(panes["color"] if shop else col)
	var idx: PackedInt32Array = out[ArrayMesh.ARRAY_INDEX]
	var src_idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if base == 0:
		idx.append_array(src_idx)
	else:
		for j: int in src_idx:
			idx.append(j + base)
	out[ArrayMesh.ARRAY_VERTEX] = all_v
	out[ArrayMesh.ARRAY_NORMAL] = all_n
	out[ArrayMesh.ARRAY_COLOR] = cols
	out[ArrayMesh.ARRAY_INDEX] = idx
