class_name CarVinyl
extends RefCounted
## Vinyls of a build plan: a second pass over the paint (body and painted parts) that draws the
## pattern in the car's frame, in the same small blocks on every car. Sizes come from the car's
## fit data ([CarParts]).

const SHADER: Shader = preload("res://assets/shaders/car_vinyl.gdshader")
## Offset of a part in the car's frame, so a pattern runs across doors and hood.
const OFFSET := &"versatz"
## The flames pattern: orange unless another colour is chosen.
const FLAMES := 3

var _mat: ShaderMaterial = null
var _size: Dictionary = {}


func setup(typ: StringName) -> void:
	_size = CarParts.fit_of(typ).get("masse", {})


## Tells [param mi] below [param scene] where it sits (doors, hood and boot lid closed).
static func place(mi: MeshInstance3D, scene: Node3D) -> void:
	var at := Vector3.ZERO
	var node: Node = mi
	while node != null and node != scene:
		at += (node as Node3D).position
		node = node.get_parent()
	mi.set_instance_shader_parameter(OFFSET, at)


## Lays the vinyl of [param plan] over [param paint] or takes it off.
func apply(plan: Dictionary, paint: StandardMaterial3D) -> void:
	if paint == null:
		return
	var pattern := int(plan.get("vinyl", 0))
	if pattern <= 0 or _size.is_empty():
		paint.next_pass = null
		return
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
		var ends := Vector2(-float(_size["vorn"]), -float(_size["hinten"]))
		_mat.set_shader_parameter(&"enden", ends)
		_mat.set_shader_parameter(&"seite", Vector2(_size["unten"], _size["guertel"]))
		_mat.set_shader_parameter(&"scheibe", -float(_size["scheibe"]))
	var wish := str(plan.get("vinyl_farbe", ""))
	_mat.set_shader_parameter(&"muster", pattern)
	var own := NeonPalette.NEON_ORANGE if pattern == FLAMES else _contrast(paint)
	_mat.set_shader_parameter(&"farbe", Color(wish) if not wish.is_empty() else own)
	_mat.set_shader_parameter(&"rau", paint.roughness)
	_mat.set_shader_parameter(&"metall", paint.metallic)
	paint.next_pass = _mat


## Without a chosen colour: light on dark paint, dark on light paint.
static func _contrast(paint: StandardMaterial3D) -> Color:
	var light := paint.albedo_color.get_luminance() > 0.45
	return NeonPalette.NIGHT_SKY if light else NeonPalette.CITY_GRADE_HIGH
