class_name SnowCapMaterials
extends RefCounted
## Materials of the snow caps ([SnowCaps], snow_cap.gdshader): buildings, cars
## and plants differ in thickness, overhang and how they scale with the face size.

const SHADER: Shader = preload("res://assets/shaders/snow_cap.gdshader")
## Cars only: with the instance parameter snow_keep.
const CAR_SHADER: Shader = preload("res://assets/shaders/snow_cap_car.gdshader")

static var _building: ShaderMaterial
static var _car: ShaderMaterial
static var _plant: ShaderMaterial
static var _bank: ShaderMaterial
static var _prop: ShaderMaterial


## Material for a [SnowCaps] mode.
static func for_mode(mode: int) -> ShaderMaterial:
	if mode == SnowCaps.VEHICLE:
		return car()
	if mode == SnowCaps.PLANT:
		return plant()
	if mode == SnowCaps.BANK:
		return bank()
	if mode == SnowCaps.PROP:
		return prop()
	return building()


## Buildings: roofs, ledges, sills (defaults of the shader).
static func building() -> ShaderMaterial:
	if _building == null:
		_building = ShaderMaterial.new()
		_building.shader = SHADER
	return _building


## Snow cushions on tree crowns and bushes: chunky, not scaled by face size.
static func plant() -> ShaderMaterial:
	if _plant == null:
		_plant = ShaderMaterial.new()
		_plant.shader = SHADER
		_plant.set_shader_parameter("max_thickness", 0.14)
		_plant.set_shader_parameter("overhang", 0.05)
		_plant.set_shader_parameter("droop", 0.04)
		_plant.set_shader_parameter("steps", 3.0)
		_plant.set_shader_parameter("by_size", false)
	return _plant


## Snow on cars: roof, bonnet and boot (about 1–1.5 m wide) get 8–12 cm in
## three steps, narrow ledges under the windows only a trace (scaled by width
## like on buildings); small overhang, no droop. The instance parameter
## snow_keep lets it blow off while driving.
static func car() -> ShaderMaterial:
	if _car == null:
		_car = ShaderMaterial.new()
		_car.shader = CAR_SHADER
		_car.set_shader_parameter("max_thickness", 0.18)
		_car.set_shader_parameter("full_width", 1.0)
		_car.set_shader_parameter("overhang", 0.03)
		_car.set_shader_parameter("droop", 0.0)
		_car.set_shader_parameter("steps", 3.0)
	return _car


## Snow banks on the kerbs: a soft, rounded ridge that grows smoothly and
## leans out over the street side.
static func bank() -> ShaderMaterial:
	if _bank == null:
		_bank = ShaderMaterial.new()
		_bank.shader = SHADER
		_bank.set_shader_parameter("max_thickness", 0.18)
		_bank.set_shader_parameter("overhang", 0.22)
		_bank.set_shader_parameter("droop", 0.12)
		_bank.set_shader_parameter("by_size", false)
		_bank.set_shader_parameter("soft", true)
	return _bank


## Light snow on street furniture and lamps (benches, bins, lamp heads): a few
## centimetres, soft, far thinner than the kerb banks.
static func prop() -> ShaderMaterial:
	if _prop == null:
		_prop = ShaderMaterial.new()
		_prop.shader = SHADER
		_prop.set_shader_parameter("max_thickness", 0.04)
		_prop.set_shader_parameter("overhang", 0.015)
		_prop.set_shader_parameter("droop", 0.01)
		_prop.set_shader_parameter("by_size", false)
		_prop.set_shader_parameter("soft", true)
	return _prop
