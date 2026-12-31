class_name PlayerCarDents
extends RefCounted
## Shows the damage of the player's car: swaps the opaque surfaces of its GLB for a shader
## with dents the first time it is hit, then only feeds it the values from the simulation.

const SHADER: Shader = preload("res://assets/shaders/vehicle_dented_part.gdshader")

var _car: PlayerCar = null
var _materials: Array[ShaderMaterial] = []
var _damage: float = 0.0


## [param values]: damage, then x, z, depth of three dents ([code]Damage::values[/code]).
func show_on(car: PlayerCar, values: PackedFloat32Array) -> void:
	if car != _car:
		_car = car
		_materials.clear()
		_damage = 0.0
	if values.is_empty() or is_equal_approx(values[0], _damage):
		return
	_damage = values[0]
	if _materials.is_empty():
		_convert(car)
	for mat: ShaderMaterial in _materials:
		mat.set_shader_parameter(&"schaden", _damage)
		for d: int in 3:
			var dent := Vector3(values[1 + d * 3], values[2 + d * 3], values[3 + d * 3])
			mat.set_shader_parameter(StringName("delle_%d" % (d + 1)), dent)


func _convert(car: PlayerCar) -> void:
	if car.parts == null or car.parts.scene == null:
		return
	var to_car := car.global_transform.affine_inverse()
	for node: Node in car.parts.scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or String(mi.name).contains(VehicleModels.WHEEL_MARK):
			continue
		var rel := to_car * mi.global_transform
		for s: int in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as StandardMaterial3D
			if src == null or src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			if src.albedo_texture != null:
				continue
			var mat := _material(src, rel)
			mi.set_surface_override_material(s, mat)
			_materials.append(mat)
			var vinyl := src.next_pass as ShaderMaterial
			# The dented surface has its own light of the lamps.
			if vinyl != null and not LampLight.is_pass(vinyl):  # its dents must follow the paint below
				mat.next_pass = vinyl.duplicate() as ShaderMaterial
				mat.next_pass.next_pass = null
				_place(mat.next_pass as ShaderMaterial, rel)
				_materials.append(mat.next_pass as ShaderMaterial)


static func _material(src: StandardMaterial3D, rel: Transform3D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"farbe", src.albedo_color)
	mat.set_shader_parameter(&"rau", src.roughness)
	mat.set_shader_parameter(&"metall", src.metallic)
	var glow := Color.BLACK
	if src.emission_enabled:
		glow = (src.emission.srgb_to_linear() * src.emission_energy_multiplier).linear_to_srgb()
	mat.set_shader_parameter(&"leuchten", glow)
	_place(mat, rel)
	return mat


## Dents are computed in the car's frame; [param rel] leads from the part to the car.
static func _place(mat: ShaderMaterial, rel: Transform3D) -> void:
	mat.set_shader_parameter(&"zum_auto", Projection(rel))
	mat.set_shader_parameter(&"vom_auto", Projection(rel.affine_inverse()))
