class_name CharacterMesh
extends RefCounted
## Baut Voxel-Meshes für Figuren: die matten Flächen bekommen einen leichten
## Eigenglanz, damit Bürger:innen und Hunde in der dunklen Stadt lesbar bleiben.

## Stärke des Eigenglanzes der matten Flächen.
const LIFT_ENERGY: float = 0.6

## Gemeinsames Material mit Vertexfarben und Eigenglanz.
static var _lit_material: StandardMaterial3D = null


## Wie [method VoxelMeshBuilder.build], aber mit aufgehelltem Mattmaterial.
static func build(model: VoxelModel) -> ArrayMesh:
	var mesh: ArrayMesh = VoxelMeshBuilder.build(model)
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
