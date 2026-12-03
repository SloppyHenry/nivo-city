class_name InteriorLook
extends RefCounted
## Materialien für innen (GI.7). Die GLB-Materialien sind für die Stadt aus
## der Ferne gemacht: Neon ×3 und leuchtende Fensterscheiben (`glaslicht`)
## überstrahlen einen kleinen Raum. Innen wird Neon gedämpft, und die
## Fensterleuchten der Hülle werden zu klarem Glas (nur die Etagen-Hülle, die
## gezeigt wird, solange die Figur drin ist; die Stadt-Hülle bleibt unberührt).
## Farben bleiben die des Modells (aus `NeonPalette` erzeugt). Nur Hauptthread.

## Neon innen: so hell, dass Glow greift, aber nicht den Raum weiß macht.
const NEON_INSIDE := 1.1
## Klare Scheibe statt Fensterleuchte (Deckkraft).
const GLASS_ALPHA := 0.18
const WINDOW_LIGHT := "glaslicht"

## Innen-Fassungen, je Original-Material einmal angelegt (nur Hauptthread).
static var _cache: Dictionary = {}


## Setzt auf [mi] die Innen-Materialien als Oberflächen-Overrides.
static func apply(mi: MeshInstance3D) -> void:
	for s: int in mi.mesh.get_surface_count() if mi.mesh != null else 0:
		var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
		if mat == null:
			continue
		if not _cache.has(mat):
			_cache[mat] = inside_material(mat)
		if _cache[mat] != mat:
			mi.set_surface_override_material(s, _cache[mat])


## Innen-Fassung von [mat]; [mat] selbst, wenn nichts zu tun ist.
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


## Leuchtende Scheibe als klares, leicht getöntes Glas.
static func clear_glass(mat: StandardMaterial3D) -> StandardMaterial3D:
	var glass := mat.duplicate() as StandardMaterial3D
	glass.emission_enabled = false
	glass.albedo_color = Color(mat.albedo_color.darkened(0.6), GLASS_ALPHA)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.1
	glass.metallic_specular = 0.8
	return glass


## Innen-Materialien für eine fertige Node (Möbel); GLB-Lichter (Blender-Watt)
## werden wie die Raumlichter normiert.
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
