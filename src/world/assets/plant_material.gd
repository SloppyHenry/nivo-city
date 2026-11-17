class_name PlantMaterial
extends RefCounted
## Tauscht in einer Pflanzen-Szene die Materialien der biegsamen Teile gegen
## ShaderMaterials mit plant_wind.gdshader (A2.1). Albedo und Emission bleiben
## erhalten. Biegsam sind Meshes, deren Name auf _gras, _bluehen, _laub, _krone
## oder _lichter endet; biege_hoehe_m/steifheit kommen aus den GLB-extras.

## Der gemeinsame Wind-Shader aller Pflanzen.
const SHADER: Shader = preload("res://assets/shaders/plant_wind.gdshader")
## Wind-Faktor je Mesh-Endung (Baumkronen dämpfen auf 0.3).
const SUFFIX_FACTOR: Dictionary = {
	"_gras": 1.0, "_bluehen": 1.0, "_laub": 0.6, "_krone": 0.3, "_lichter": 1.0
}
## Vorgabe für biege_hoehe, wenn das GLB keines liefert.
const DEFAULT_BEND_HEIGHT: float = 0.4

static var _cache: Dictionary = {}


## Wendet den Wind-Shader auf alle biegsamen Meshes unterhalb von [root] an.
## [bend_height] überschreibt biege_hoehe_m, wenn > 0.
static func apply(root: Node, bend_height: float = -1.0) -> void:
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		var factor: float = factor_for(mi.name)
		if factor < 0.0:
			continue
		var extras: Dictionary = mi.get_meta("extras", {}) as Dictionary
		if mi.name.ends_with("_lichter") and mi.get_parent() is MeshInstance3D:
			extras = (mi.get_parent() as MeshInstance3D).get_meta("extras", {}) as Dictionary
		var height: float = (
			bend_height
			if bend_height > 0.0
			else float(extras.get("biege_hoehe_m", DEFAULT_BEND_HEIGHT))
		)
		var stiff: float = float(extras.get("steifheit", 1.0))
		for s: int in mi.mesh.get_surface_count():
			var old: Material = mi.get_active_material(s)
			mi.set_surface_override_material(s, _material(old, height, stiff, factor))


## Wind-Faktor zur Mesh-Endung; -1 = nicht biegsam.
static func factor_for(mesh_name: String) -> float:
	for suffix: String in SUFFIX_FACTOR:
		if mesh_name.ends_with(suffix):
			return float(SUFFIX_FACTOR[suffix])
	return -1.0


## Wind-ShaderMaterial zu einem Ursprungsmaterial (für flatten_plant, A2.2).
static func material_for(
	old: Material, height: float, stiff: float, factor: float
) -> ShaderMaterial:
	return _material(old, height, stiff, factor)


## ShaderMaterial mit übernommenen Albedo/Emission des alten Materials; gecacht.
static func _material(old: Material, height: float, stiff: float, factor: float) -> ShaderMaterial:
	var key: String = (
		"%d_%.2f_%.2f_%.2f" % [old.get_instance_id() if old else 0, height, stiff, factor]
	)
	if _cache.has(key):
		return _cache[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = SHADER
	if old is BaseMaterial3D:
		var b: BaseMaterial3D = old as BaseMaterial3D
		m.set_shader_parameter(&"albedo", b.albedo_color)
		m.set_shader_parameter(&"roughness", b.roughness)
		if b.emission_enabled:
			m.set_shader_parameter(&"emission", b.emission)
			m.set_shader_parameter(&"emission_energy", b.emission_energy_multiplier)
	m.set_shader_parameter(&"bend_height", height)
	m.set_shader_parameter(&"stiffness", stiff)
	m.set_shader_parameter(&"wind_factor", factor)
	_cache[key] = m
	return m
