class_name CityLook
extends RefCounted
## The look of the houses at night ([code]city_look.gdshaderinc[/code]): deep window colors and dark
## walls in both stages. The houses of the Broadway bring their own and go without.

const OWN_LOOK: Array[String] = ["broadway/"]
const PARAMETER := &"city_look"

static var _plain: ShaderMaterial


## Whether model [param key] ("group/model") has a look of its own.
static func has_own(key: String) -> bool:
	return OWN_LOOK.any(func(group: String) -> bool: return key.begins_with(group))


## [param mesh] of model [param key] with the materials that fit it, near or far stage.
static func worn(key: String, mesh: Mesh) -> Mesh:
	if mesh == null or not has_own(key):
		return mesh
	for i: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as ShaderMaterial
		if mat == null or mat.shader == null:
			continue
		if mat.shader.resource_path == SurfaceMerger.SHADER_PATH:
			mesh.surface_set_material(i, _without())
		elif mat.shader.resource_path == FarMerger.SHADER_PATH:
			mat.set_shader_parameter(PARAMETER, 0.0)
	return mesh


## The shared material of the near stage without the look.
static func _without() -> ShaderMaterial:
	if _plain == null:
		_plain = SurfaceMerger.material().duplicate() as ShaderMaterial
		_plain.set_shader_parameter(PARAMETER, 0.0)
	return _plain
