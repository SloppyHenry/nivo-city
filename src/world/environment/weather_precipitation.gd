class_name WeatherPrecipitation
extends Node3D
## Rain streaks and voxel snow flakes in a box around the camera (GPU particles
## that move with the camera, so fast travel never leaves the weather behind). The shader drops
## what would fall below a roof ([SnowShelter]).

const SHADER: Shader = preload("res://assets/shaders/precipitation.gdshader")

const BOX := Vector3(46.0, 1.0, 46.0)
## Snow falls closer around the camera: small flakes far away drop below a pixel.
const SNOW_BOX := Vector3(22.0, 30.0, 22.0)
## Spawn height above the camera and fall time (s).
const HEIGHT := 18.0
const RAIN_AMOUNT := 9000
const SNOW_AMOUNT := 7000
const RAIN_SPEED := 22.0
const SNOW_SPEED := 2.2
## Distance (m) over which particles fade in in front of the camera.
const NEAR_FADE := Vector2(1.5, 5.0)
## Sideways drift at full wind (m/s).
const WIND_DRIFT := 9.0
## A new game starts with the air full of flakes; later the weather comes up slowly by itself,
## and computing a whole fall at once would only cost a long frame.
const HEAD_START_S := 5.0

var _rain: GPUParticles3D
var _snow: GPUParticles3D
var _age := 0.0


func _ready() -> void:
	_rain = _make(RAIN_AMOUNT, _rain_mesh(), RAIN_SPEED, 0.1, BOX)
	_snow = _make(SNOW_AMOUNT, _snow_mesh(), SNOW_SPEED, 0.6, SNOW_BOX)
	# Slow flakes start anywhere in a tall box around the camera, not only above it.
	_snow.position.y = 2.0 - HEIGHT
	add_child(_rain)
	add_child(_snow)


func _process(delta: float) -> void:
	if _age <= HEAD_START_S:
		_age += delta
		if _age > HEAD_START_S:
			_rain.preprocess = 0.0
			_snow.preprocess = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		global_position = cam.global_position + Vector3.UP * HEIGHT


## [rain], [snow], [wind] 0..1 from the weather model.
func show_weather(rain: float, snow: float, wind: float) -> void:
	_drive(_rain, rain, wind)
	_drive(_snow, snow, wind)


func _drive(p: GPUParticles3D, amount: float, wind: float) -> void:
	p.emitting = amount > 0.02
	p.amount_ratio = clampf(amount, 0.0, 1.0)
	var mat := p.process_material as ParticleProcessMaterial
	mat.direction = Vector3(wind * 0.4, -1.0, wind * 0.15).normalized()
	mat.gravity = Vector3(wind * WIND_DRIFT, mat.gravity.y, wind * WIND_DRIFT * 0.3)


func _make(amount: int, mesh: Mesh, speed: float, spread: float, box: Vector3) -> GPUParticles3D:
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = box * 0.5
	mat.direction = Vector3.DOWN
	mat.spread = spread * 30.0
	mat.initial_velocity_min = speed * 0.9
	mat.initial_velocity_max = speed * 1.1
	mat.gravity = Vector3(0.0, -speed * 0.2, 0.0)
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = (HEIGHT + 4.0) / speed
	p.preprocess = p.lifetime
	p.local_coords = true
	p.process_material = mat
	p.draw_pass_1 = mesh
	p.visibility_aabb = AABB(
		-box * 0.5 - Vector3(0, HEIGHT + 4.0, 0), box + Vector3(0, HEIGHT + 8.0, 0)
	)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	return p


static func _rain_mesh() -> Mesh:
	var m := QuadMesh.new()
	m.size = Vector2(0.025, 0.7)
	m.material = _material(NeonPalette.RAIN, 0.2, true)
	return m


static func _snow_mesh() -> Mesh:
	var m := BoxMesh.new()
	m.size = Vector3.ONE * 0.09
	m.material = _material(NeonPalette.SNOW, 0.9, false)
	return m


static func _material(color: Color, alpha: float, streak: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("tint", Color(color, alpha))
	mat.set_shader_parameter("streak", streak)
	mat.set_shader_parameter("near_fade", NEAR_FADE)
	return mat
