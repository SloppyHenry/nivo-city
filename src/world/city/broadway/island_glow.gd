class_name IslandGlow
extends RefCounted
## Neon of the Broadway houses at the strength of the other quarters: as modelled it is made for
## a picture from afar, and close by its glow hid the letters and the street. The screens have
## their own shaders ([BroadwayScreens]) and stay the brightest part.

const NEON := "vx_neon_"
const ENERGY := 1.5
## Cold white of the models; it becomes warm cream.
const WHITE := "vx_neon_f4f0ff"


## Changes the materials on the mesh of [param node], which all houses of a model share.
static func soften(node: GeometryInstance3D) -> void:
	var mi := node as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	for i: int in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or not mat.emission_enabled or not mat.resource_name.begins_with(NEON):
			continue
		mat.emission_energy_multiplier = minf(mat.emission_energy_multiplier, ENERGY)
		if mat.resource_name == WHITE:
			mat.emission = NeonPalette.LAMP_WARM
