class_name AssetTheme
extends RefCounted
## Recolors GLB instances according to a color scheme (port of
## building_light_theme.gd). The roles come from the "lichtrollen" extras
## (JSON: material name -> role). "original"/an empty scheme restores the
## import colors. One material per (material, color), shared across all
## instances (cache).

## Material-Cache: "materialname|farbe" -> Material.
static var _cache: Dictionary = {}


## Applies [scheme] (role -> color, see AssetSchemes) to [root].
static func apply(root: Node3D, scheme: Dictionary) -> void:
	var roles := _roles(root)
	for mi: MeshInstance3D in _meshes(root):
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var base: Material = mi.mesh.surface_get_material(s)
			if base == null or not roles.has(base.resource_name):
				continue
			var role := String(roles[base.resource_name]).trim_suffix("_lampe")
			if not scheme.has(StringName(role)):
				mi.set_surface_override_material(s, null)
				continue
			mi.set_surface_override_material(s, _tinted(base, scheme[StringName(role)]))


## Applies scheme [name]; "original" resets all overrides.
static func apply_named(root: Node3D, name: String) -> void:
	apply(root, AssetSchemes.by_name(name))


## Random but per-seed stable scheme; returns the name.
static func apply_seeded(root: Node3D, seed_value: int) -> String:
	var names := AssetSchemes.names()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pick := names[rng.randi_range(0, names.size() - 1)]
	apply_named(root, pick)
	return pick


## Recolored material: duplicate with the new color, alpha stays; cache per pair.
static func _tinted(base: Material, color: Color) -> Material:
	var key := "%s|%s" % [base.resource_name, color.to_html()]
	if _cache.has(key):
		return _cache[key] as Material
	var m: Material = base.duplicate()
	if m is BaseMaterial3D:
		var bm := m as BaseMaterial3D
		bm.albedo_color = Color(color.r, color.g, color.b, bm.albedo_color.a)
		if bm.emission_enabled:
			bm.emission = color
	_cache[key] = m
	return m


## The instance's roles from the "lichtrollen" extras (JSON or dictionary).
static func _roles(root: Node3D) -> Dictionary:
	var raw: Variant = GlbMeta.extras(root).get(&"lichtrollen", null)
	if raw == null:
		return {}
	if raw is String:
		var parsed: Variant = JSON.parse_string(String(raw))
		return parsed as Dictionary if parsed is Dictionary else {}
	return raw as Dictionary


## All MeshInstance3D below [root] (including root itself).
static func _meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		out.append(root as MeshInstance3D)
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		out.append(n as MeshInstance3D)
	return out
