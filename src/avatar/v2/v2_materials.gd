class_name V2Materials
extends RefCounted
## Material recoloring for NivopixelV2 (Smooth/Quaternius) GLBs from AvatarConfig colors
## or explicit Color dictionaries (used by citizens). Caches created materials.

const BODY_ROLES: Dictionary = {
	"Skin": "haut",
	"Shirt": "oberteil",
	"Clothes": "oberteil",
	"Main": "oberteil",
	"Pants": "unterteil",
	"DarkClothes": "unterteil",
	"DarkGreen": "unterteil",
	"Vest": "jacke",
	"Band": "jacke",
	"Detail": "jacke",
	"Details": "jacke",
	"Grey": "jacke",
	"Black": "jacke",
	"Belt": "schuhe",
	"Brown": "schuhe",
	"schuh": "schuhe",
}
const GLOW_SLOTS: Array[String] = ["neon", "display", "led", "spitze"]

static var _cache: Dictionary = {}


## Recolors a body mesh using palette indices from [param colors].
static func apply_body(root: Node, colors: Dictionary, outfit_id: String = "") -> void:
	var resolved := _resolve_palette(colors)
	apply_body_colors(root, resolved, outfit_id)


## Recolors a body mesh using explicit [Color] values per role.
static func apply_body_colors(root: Node, colors: Dictionary, outfit_id: String = "") -> void:
	for mi: MeshInstance3D in _meshes(root):
		for i: int in mi.mesh.get_surface_count():
			var slot := _surface_name(mi.mesh, i)
			if slot == "schuh_sohle" and colors.has("schuhe"):
				mi.set_surface_override_material(
					i, _mat((colors["schuhe"] as Color).darkened(0.45), 0.85, 0.0)
				)
				continue
			var role := str(BODY_ROLES.get(slot, ""))
			if slot == "Black" and outfit_id.begins_with("doctor"):
				role = "unterteil"
			if role.is_empty() or not colors.has(role):
				continue
			mi.set_surface_override_material(i, _mat(colors[role] as Color, 0.72, 0.0))


## Recolors a monitor head (`kopf_*.glb`): housing, accent, glass screen, emissive face.
static func apply_head(root: Node, colors: Dictionary) -> void:
	apply_head_colors(root, _resolve_palette(colors))


static func apply_head_colors(root: Node, colors: Dictionary) -> void:
	var case_col: Color = colors.get("gehaeuse", NeonPalette.METAL)
	var face_col: Color = colors.get("gesicht", NeonPalette.NEON_CYAN)
	for mi: MeshInstance3D in _meshes(root):
		for i: int in mi.mesh.get_surface_count():
			var slot := _surface_name(mi.mesh, i)
			if slot == "gehaeuse":
				mi.set_surface_override_material(i, _mat(case_col, 0.42, 0.0))
			elif slot == "gehaeuse_akzent":
				mi.set_surface_override_material(i, _mat(case_col.darkened(0.35), 0.48, 0.0))
			elif slot == "bildschirm":
				mi.set_surface_override_material(i, _screen_mat(i, mi))
			elif slot == "neon":
				mi.set_surface_override_material(i, _face_mat(face_col))


## The face pixels are thin slabs that partly sink into the curved glass, so both are
## drawn in the transparent pass (no depth write) with the face on top: no z-fighting.
static func _screen_mat(index: int, mi: MeshInstance3D) -> StandardMaterial3D:
	if _cache.has("__screen"):
		return _cache["__screen"] as StandardMaterial3D
	var src := mi.mesh.surface_get_material(index) as BaseMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = src.albedo_color if src != null else Color(0.01, 0.01, 0.015)
	m.albedo_color.a = 0.98
	m.roughness = 0.1
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = 0
	_cache["__screen"] = m
	return m


static func _face_mat(col: Color) -> StandardMaterial3D:
	var key := "__face_" + col.to_html()
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D
	var m := _mat(col, 0.2, NeonPalette.GLOW_ENERGY_DEFAULT * 1.4).duplicate() as StandardMaterial3D
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = 1
	_cache[key] = m
	return m


## Recolors hair or headwear (`haar_*.glb`, `hut_*.glb`).
static func apply_headwear(root: Node, colors: Dictionary) -> void:
	apply_headwear_colors(root, _resolve_palette(colors))


static func apply_headwear_colors(root: Node, colors: Dictionary) -> void:
	var hair_col: Color = colors.get("haar", NeonPalette.HAIR_COLORS[0])
	var hat_col: Color = colors.get("kopfbedeckung", NeonPalette.CLOTHING[0])
	for mi: MeshInstance3D in _meshes(root):
		for i: int in mi.mesh.get_surface_count():
			var slot := _surface_name(mi.mesh, i)
			if slot == "haar":
				mi.set_surface_override_material(i, _mat(hair_col, 0.58, 0.0))
			elif slot == "kopfbedeckung":
				mi.set_surface_override_material(i, _mat(hat_col, 0.55, 0.0))
			elif slot == "kopfbedeckung_akzent":
				mi.set_surface_override_material(i, _mat(hat_col.darkened(0.32), 0.48, 0.0))


## Tints emissive accent slots on accessories (`zub_*.glb`) with the neon color.
static func apply_accessory(root: Node, colors: Dictionary) -> void:
	var resolved := _resolve_palette(colors)
	var neon_col: Color = resolved.get("neon", NeonPalette.NEON_CYAN)
	for mi: MeshInstance3D in _meshes(root):
		for i: int in mi.mesh.get_surface_count():
			var slot := _surface_name(mi.mesh, i).split(".")[0]
			if GLOW_SLOTS.has(slot):
				mi.set_surface_override_material(
					i, _mat(neon_col, 0.2, NeonPalette.GLOW_ENERGY_DEFAULT)
				)


static func _resolve_palette(indices: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for role: String in AvatarColors.LISTS:
		out[role] = AvatarColors.color_of(role, int(indices.get(role, 0)))
	return out


static func _mat(col: Color, roughness: float, emission: float) -> StandardMaterial3D:
	var key := "%s_%.2f_%.2f" % [col.to_html(), roughness, emission]
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission
	_cache[key] = m
	return m


static func _meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null:
			out.append(mi)
	return out


static func _surface_name(mesh: Mesh, index: int) -> String:
	if mesh is ArrayMesh:
		var sname := (mesh as ArrayMesh).surface_get_name(index)
		if not sname.is_empty():
			return sname
	var mat := mesh.surface_get_material(index)
	return mat.resource_name if mat != null else ""
