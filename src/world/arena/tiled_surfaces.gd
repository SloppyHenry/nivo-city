class_name TiledSurfaces
extends RefCounted
## Tiled textures on walls, floors and ceilings of the arena. The model carries only material
## names, `vx_kachel_<motif>`; the pictures `<motif>_albedo.png` and, if there is one,
## `<motif>_normal.png` lie in [constant DIR]. Without the picture the plain color stays.

const SLOT := "vx_kachel_"
const DIR := "res://assets/textures/konzert/flaechen/%s_%s.png"
## Edge of a tile (m) unless the list `kacheln_json` {motif: m} at the root says otherwise.
const TILE_M := 2.0


## Puts the textures on all meshes under [param root]; returns the motifs without a picture.
static func dress(root: Node, sizes: Dictionary, dir: String = DIR) -> PackedStringArray:
	var made := {}
	var missing := PackedStringArray()
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s: int in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var base := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if base == null or not base.resource_name.begins_with(SLOT):
				continue
			var motif := base.resource_name.trim_prefix(SLOT)
			if not made.has(motif):
				made[motif] = _tiled(base, motif, float(sizes.get(motif, TILE_M)), dir)
				if made[motif] == null:
					missing.append(motif)
			if made[motif] != null:
				mi.set_surface_override_material(s, made[motif])
	return missing


## [param base] with the pictures of [param motif], laid on from all sides, so the model
## needs no UVs; null without the picture.
static func _tiled(
	base: StandardMaterial3D, motif: String, tile: float, dir: String
) -> StandardMaterial3D:
	if not ResourceLoader.exists(dir % [motif, "albedo"]):
		return null
	var out := base.duplicate() as StandardMaterial3D
	out.albedo_color = Color.WHITE
	out.albedo_texture = load(dir % [motif, "albedo"]) as Texture2D
	if ResourceLoader.exists(dir % [motif, "normal"]):
		out.normal_enabled = true
		out.normal_texture = load(dir % [motif, "normal"]) as Texture2D
	out.uv1_triplanar = true
	out.uv1_triplanar_sharpness = 8.0
	out.uv1_scale = Vector3.ONE / maxf(tile, 0.1)
	return out
