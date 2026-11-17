class_name AssetTheme
extends RefCounted
## Färbt GLB-Instanzen nach einem Farbschema um (A0.5; Port von
## building_light_theme.gd). Die Rollen kommen aus den extras "lichtrollen"
## (JSON: Materialname -> Rolle). "original"/leeres Schema stellt die
## Importfarben wieder her. Ein Material je (Material, Farbe), über alle
## Instanzen geteilt (Cache).

## Material-Cache: "materialname|farbe" -> Material.
static var _cache: Dictionary = {}


## Wendet [scheme] (Rolle -> Farbe, siehe AssetSchemes) auf [root] an.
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


## Wendet das Schema [name] an; "original" setzt alle Overrides zurück.
static func apply_named(root: Node3D, name: String) -> void:
	apply(root, AssetSchemes.by_name(name))


## Zufälliges, aber pro seed stabiles Schema; liefert den Namen.
static func apply_seeded(root: Node3D, seed_value: int) -> String:
	var names := AssetSchemes.names()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pick := names[rng.randi_range(0, names.size() - 1)]
	apply_named(root, pick)
	return pick


## Gematerialtes Material: Duplikat mit neuer Farbe, Alpha bleibt; Cache je Paar.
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


## Die Rollen der Instanz aus den extras "lichtrollen" (JSON oder Dictionary).
static func _roles(root: Node3D) -> Dictionary:
	var raw: Variant = GlbMeta.extras(root).get(&"lichtrollen", null)
	if raw == null:
		return {}
	if raw is String:
		var parsed: Variant = JSON.parse_string(String(raw))
		return parsed as Dictionary if parsed is Dictionary else {}
	return raw as Dictionary


## Alle MeshInstance3D unterhalb von [root] (inkl. root selbst).
static func _meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		out.append(root as MeshInstance3D)
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		out.append(n as MeshInstance3D)
	return out
