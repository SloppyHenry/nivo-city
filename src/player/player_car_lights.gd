class_name PlayerCarLights
extends Node3D
## Ground light of a player car: low beam volume in front, red tail/brake spot behind.
##
## Uses the same shaders, geometry and energy values as AI traffic ([VehicleBeamVolumes],
## [VehicleLights]) so bought, brought and taken cars cast identical light on all graphics tiers.

var _beam: MultiMeshInstance3D = null
var _tail: MultiMeshInstance3D = null
var _braking: bool = false
## What the lamps throw on everything around ([CarLight]).
var source := CarLightSource.new()
var headlight_color: Color = NeonPalette.HEADLIGHT
var beam_custom: Color = Color.BLACK
var tail_custom: Color = Color.BLACK


## Builds the car's headlight SpotLight3D (same values as before).
static func build_spot(pos: Vector3) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.name = "Scheinwerfer"
	light.transform = VehicleLights.spot_local_transform(pos)
	light.spot_range = PlayerCar.LIGHT_RANGE
	light.spot_angle = PlayerCar.LIGHT_ANGLE
	light.spot_attenuation = PlayerCar.LIGHT_ATTENUATION
	light.light_energy = PlayerCar.LIGHT_ENERGY
	light.light_specular = PlayerCar.LIGHT_SPECULAR
	light.light_color = NeonPalette.HEADLIGHT
	CarLight.replaces(light)
	return light


## Builds the single-instance beam volume and rear light spot for [param model].
func setup(model: VehicleModels.Model) -> void:
	var lamps := VehicleLights.lamp_layout(
		[] as Array[Vector3] if model == null else model.scheinwerfer_m
	)
	var half_len: float = 0.5 * model.laenge_m if model != null else VehicleLights.HALF_CAR_LENGTH
	source.setup(model)
	add_child(source)
	_beam = _build_volume(lamps)
	add_child(_beam)
	_tail = _build_tail(half_len)
	add_child(_tail)
	CarLight.replaces(_beam)
	CarLight.replaces(_tail)


## Sets the headlight cone colour (matches the tuned headlamp or default [constant NeonPalette.HEADLIGHT]).
func set_headlight_color(color: Color) -> void:
	headlight_color = color
	source.color = color
	if _beam != null and _beam.multimesh != null:
		_beam.multimesh.set_instance_color(0, color)


## Shows the indicator on the side of [param steer] on the road too.
func set_steer(steer: float) -> void:
	source.signs = 0
	if absf(steer) > PlayerCarModel.BLINK_STEER:
		source.signs = CarLightSource.LEFT if steer < 0.0 else CarLightSource.RIGHT


## Switches the rear ground spot between normal taillight and brighter brake light energy.
## The indicator follows [param steer].
func set_braking(braking: bool, steer: float = 0.0) -> void:
	set_steer(steer)
	if _braking == braking:
		return
	_braking = braking
	source.braking = braking
	tail_custom = VehicleLights.beam_data(
		VehicleLights.rear_energy(braking), VehicleLights.REAR_OPACITY
	)
	if _tail != null and _tail.multimesh != null:
		_tail.multimesh.set_instance_custom_data(0, tail_custom)


func _build_volume(lamps: Vector2) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = "BeamVolume"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = 1
	headlight_color = NeonPalette.HEADLIGHT
	beam_custom = Color(VehicleBeamVolumes.ENERGY, 0.0, VehicleBeamVolumes.OPACITY, lamps.x)
	mm.set_instance_transform(0, VehicleBeamVolumes.volume_local(lamps.y))
	mm.set_instance_color(0, headlight_color)
	mm.set_instance_custom_data(0, beam_custom)
	node.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = VehicleBeamVolumes.SHADER
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _build_tail(half_len: float) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = "TailBeam"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	tail_custom = VehicleLights.beam_data(VehicleLights.PLAIN_ENERGY, VehicleLights.REAR_OPACITY)
	mm.set_instance_transform(0, VehicleLights.rear_local(half_len))
	mm.set_instance_color(0, NeonPalette.TAILLIGHT)
	mm.set_instance_custom_data(0, tail_custom)
	node.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = VehicleLights.BEAM_SHADER
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = 1 << (CityMirror.MOVER_LAYER - 1)
	return node
