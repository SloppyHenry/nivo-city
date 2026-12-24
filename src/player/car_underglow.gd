class_name CarUnderglow
extends Node3D
## Underglow of a tuned car ([CarLook]): a soft patch of light on the ground along the whole
## car plus a light that catches the sills and what stands close by.

const SHADER: Shader = preload("res://assets/shaders/car_underglow.gdshader")
## How far the patch reaches beyond the car (m) and its height above the road.
const BEYOND := 0.75
const HEIGHT := 0.045
## Light below the middle of the car.
const LIGHT_Y := 0.15
const ENERGY := 0.7
const RANGE := 3.0

var _light := OmniLight3D.new()
var _patch := MeshInstance3D.new()
var _mat := ShaderMaterial.new()


## [param size]: width and length of the car (m).
func setup(size: Vector2) -> void:
	name = "Unterboden"
	visible = false
	_light.position.y = LIGHT_Y
	_light.omni_range = RANGE
	_light.light_energy = ENERGY
	_light.light_specular = 0.0
	add_child(_light)
	var plane := PlaneMesh.new()
	plane.size = size + Vector2.ONE * BEYOND * 2.0
	_mat.shader = SHADER
	# Bright from just inside the sills outward.
	_mat.set_shader_parameter(&"kern", (size - Vector2.ONE * 0.3) / plane.size)
	plane.material = _mat
	_patch.mesh = plane
	_patch.position.y = HEIGHT
	_patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_patch)


## Glows in [param color]; "" = off.
func show_color(color: String) -> void:
	visible = not color.is_empty()
	if visible:
		_light.light_color = Color(color)
		_mat.set_shader_parameter(&"farbe", Color(color))
