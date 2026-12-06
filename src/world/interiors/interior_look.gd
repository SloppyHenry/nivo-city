class_name InteriorLook
extends RefCounted
## Materials for indoors. The GLB materials are made for the city seen from
## afar: neon ×3 and glowing window panes (`glaslicht`)
## blow out a small room. Indoors neon is dimmed, and the shell's
## window lights become clear glass (only the floor shell that is
## shown while the figure is inside; the city shell stays untouched).
## Colors stay the model's (generated from `NeonPalette`). Main thread only.

## Neon indoors: bright enough for glow, but not turning the room white.
const NEON_INSIDE := 1.1
## Clear pane instead of a window light (opacity).
const GLASS_ALPHA := 0.18
const WINDOW_LIGHT := "glaslicht"

## Indoor versions, created once per original material (main thread only).
static var _cache: Dictionary = {}


## Sets the indoor materials on [mi] as surface overrides.
static func apply(mi: MeshInstance3D) -> void:
	for s: int in mi.mesh.get_surface_count() if mi.mesh != null else 0:
		var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
		if mat == null:
			continue
		if not _cache.has(mat):
			_cache[mat] = inside_material(mat)
		if _cache[mat] != mat:
			mi.set_surface_override_material(s, _cache[mat])


## Indoor version of [mat]; [mat] itself if there is nothing to do.
static func inside_material(mat: StandardMaterial3D) -> StandardMaterial3D:
	if mat == null:
		return null
	if mat.resource_name.contains(WINDOW_LIGHT):
		return clear_glass(mat)
	if mat.emission_enabled and mat.emission_energy_multiplier > NEON_INSIDE:
		var dim := mat.duplicate() as StandardMaterial3D
		dim.emission_energy_multiplier = NEON_INSIDE
		return dim
	return mat


## Glowing pane as clear, slightly tinted glass.
static func clear_glass(mat: StandardMaterial3D) -> StandardMaterial3D:
	var glass := mat.duplicate() as StandardMaterial3D
	glass.emission_enabled = false
	glass.albedo_color = Color(mat.albedo_color.darkened(0.6), GLASS_ALPHA)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.1
	glass.metallic_specular = 0.8
	return glass


## Indoor materials for a finished node (furniture); GLB lights (Blender watts)
## are normalized like the room lights.
static func tune_node(root: Node) -> void:
	for node: Node in root.find_children("*", "OmniLight3D", true, false):
		var light := node as OmniLight3D
		light.light_energy = InteriorModel.SLOT_ENERGY
		light.omni_range = InteriorModel.SLOT_RANGE
		light.shadow_enabled = false
	var nodes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		nodes.append(root)
	for node: Node in nodes:
		apply(node as MeshInstance3D)
