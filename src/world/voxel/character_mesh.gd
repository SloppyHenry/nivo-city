class_name CharacterMesh
extends RefCounted
## Baut Voxel-Meshes für Figuren: die matten Flächen bekommen aufgehellte
## Vertexfarben und einen leichten Eigenglanz, damit Bürger:innen und Hunde
## in der dunklen Stadt lesbar bleiben. Leuchtende Flächen bleiben unverändert.

## Stärke des Eigenglanzes der matten Flächen.
const LIFT_ENERGY: float = 0.6

## Multiplikator der Vertexfarben (sRGB-Werte 0..1) der matten Flächen.
const FIGURE_LIFT: float = 1.5

## Mindestwert der Vertexfarben nach dem Aufhellen.
const FIGURE_FLOOR: float = 0.24

## Gemeinsames Material mit Vertexfarben und Eigenglanz.
static var _lit_material: StandardMaterial3D = null
## Fertige Meshes je Voxel-Inhalt: gleiche Beine, Arme usw. werden nur einmal gebaut.
static var _meshes: Dictionary = {}


## Wie [method VoxelMeshBuilder.build], aber mit aufgehelltem Mattmaterial.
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


## Erzeugt das aufgehellte Material einmalig.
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


## Hellt einen sRGB-Farbwert auf und klemmt ihn; Alpha bleibt unverändert.
static func _lift(c: Color) -> Color:
	var lifted := Color()
	lifted.r = clampf(c.r * FIGURE_LIFT, FIGURE_FLOOR, 1.0)
	lifted.g = clampf(c.g * FIGURE_LIFT, FIGURE_FLOOR, 1.0)
	lifted.b = clampf(c.b * FIGURE_LIFT, FIGURE_FLOOR, 1.0)
	lifted.a = c.a
	return lifted


## Hellt die Vertexfarben aller matten Surfaces auf und baut das Mesh neu.
## Godot bietet kein.surface_update_attribute (geprüft: fehlt in 4.7), daher werden
## alle Surfaces in gleicher Reihenfolge mit gleicher Materialzuordnung neu angelegt.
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


## Eine Surface ist matt (StandardMaterial3D) und hat Vertexfarben.
static func _is_matte(mesh: ArrayMesh, surface: int) -> bool:
	var arrays: Array = mesh.surface_get_arrays(surface)
	return (
		arrays[Mesh.ARRAY_COLOR] != null
		and mesh.surface_get_material(surface) is StandardMaterial3D
	)
