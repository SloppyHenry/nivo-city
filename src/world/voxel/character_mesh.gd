class_name CharacterMesh
extends RefCounted
## Builds voxel meshes for figures: the matte surfaces get brightened
## vertex colors and a slight self-illumination, so citizens and dogs
## stay readable in the dark city. Glowing surfaces stay unchanged.

## Strength of the self-illumination of the matte surfaces.
const LIFT_ENERGY: float = 0.6

## Multiplier of the vertex colors (sRGB values 0..1) of the matte surfaces.
const FIGURE_LIFT: float = 1.5

## Minimum value of the vertex colors after brightening.
const FIGURE_FLOOR: float = 0.24

## Shared material with vertex colors and self-illumination.
static var _lit_material: StandardMaterial3D = null
## Finished meshes per voxel content: identical legs, arms etc. are built only once.
static var _meshes: Dictionary = {}


## Like [method VoxelMeshBuilder.build], but with the brightened matte material.
static func build(model: VoxelModel) -> ArrayMesh:
	var key := var_to_bytes(
		[model.size, model.voxel_size, model.data, model.palette, model.energies]
	)
	if _meshes.has(key):
		return _meshes[key]
	var mesh: ArrayMesh = VoxelMeshBuilder.build(model)
	_meshes[key] = mesh
	_brighten(mesh)
	for i: int in mesh.get_surface_count():
		if mesh.surface_get_material(i) is StandardMaterial3D:
			mesh.surface_set_material(i, _lit())
	return mesh


## Creates the brightened material once.
static func _lit() -> StandardMaterial3D:
	if _lit_material == null:
		_lit_material = StandardMaterial3D.new()
		_lit_material.vertex_color_use_as_albedo = true
		_lit_material.vertex_color_is_srgb = true
		_lit_material.roughness = VoxelMeshBuilder.ROUGHNESS
		_lit_material.emission_enabled = true
		_lit_material.emission = NeonPalette.AMBIENT
		_lit_material.emission_energy_multiplier = LIFT_ENERGY
	return _lit_material


## Brightens an sRGB color value and clamps it; alpha stays unchanged.
static func _lift(c: Color) -> Color:
	var lifted := Color()
	lifted.r = clampf(c.r * FIGURE_LIFT, FIGURE_FLOOR, 1.0)
	lifted.g = clampf(c.g * FIGURE_LIFT, FIGURE_FLOOR, 1.0)
	lifted.b = clampf(c.b * FIGURE_LIFT, FIGURE_FLOOR, 1.0)
	lifted.a = c.a
	return lifted


## Brightens the vertex colors of all matte surfaces and rebuilds the mesh.
## Godot has no surface_update_attribute (checked: missing in 4.7), so
## all surfaces are recreated in the same order with the same material assignment.
static func _brighten(mesh: ArrayMesh) -> void:
	var saved_arrays: Array[Array] = []
	var saved_materials: Array[Material] = []
	for i: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(i)
		if _is_matte(mesh, i):
			var lifted: PackedColorArray = PackedColorArray()
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] as PackedColorArray
			for c: Color in colors:
				lifted.append(_lift(c))
			arrays[Mesh.ARRAY_COLOR] = lifted
		saved_arrays.append(arrays)
		saved_materials.append(mesh.surface_get_material(i))
	mesh.clear_surfaces()
	for i: int in saved_arrays.size():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, saved_arrays[i])
		mesh.surface_set_material(i, saved_materials[i])


## A surface is matte (StandardMaterial3D) and has vertex colors.
static func _is_matte(mesh: ArrayMesh, surface: int) -> bool:
	var arrays: Array = mesh.surface_get_arrays(surface)
	return (
		arrays[Mesh.ARRAY_COLOR] != null
		and mesh.surface_get_material(surface) is StandardMaterial3D
	)
