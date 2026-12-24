class_name CarVinyl
extends RefCounted
## Second pass over the paint (body and painted parts) of a tuned car: the finishes a plain
## material can't show ([constant COATS]) and the vinyls, drawn in the car's frame in the same
## small blocks on every car. Sizes come from the car's fit data ([CarParts]). Matt or glossy
## paint without a vinyl has no second pass.

const SHADER: Shader = preload("res://assets/shaders/car_vinyl.gdshader")
## Offset of a part in the car's frame, so a pattern runs across doors and hood.
const OFFSET := &"versatz"
## The flames pattern: orange unless another colour is chosen.
const FLAMES := 3
## First finish ([constant CarLook.FINISH_ROUGH]) that is drawn here: metallic, pearl, high gloss
## and chrome.
const COATS := 2
## What shiny paint reflects at any time: night sky, city lights, street.
const MIRROR: Dictionary = {
	&"himmel": NeonPalette.AMBIENT_SKY,
	&"dunst": NeonPalette.MOON,
	&"strasse": NeonPalette.CITY_SKYGLOW,
	&"licht_warm": NeonPalette.WINDOW_WARM,
	&"licht_kalt": NeonPalette.NEON_CYAN,
	&"licht_pink": NeonPalette.NEON_PINK,
}

## Paint -> its second pass.
var _mats: Dictionary = {}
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


## Lays [param finish] and the vinyl of [param plan] over [param paint] or takes them off.
func apply(plan: Dictionary, finish: int, paint: StandardMaterial3D) -> void:
	if paint == null:
		return
	var pattern := 0 if _size.is_empty() else int(plan.get("vinyl", 0))
	if pattern <= 0 and finish < COATS:
		paint.next_pass = null
		return
	var mat := _pass_of(paint)
	mat.set_shader_parameter(&"finish", finish)
	mat.set_shader_parameter(&"grund", paint.albedo_color)
	var wish := str(plan.get("vinyl_farbe", ""))
	mat.set_shader_parameter(&"muster", pattern)
	var own := NeonPalette.NEON_ORANGE if pattern == FLAMES else _contrast(paint)
	mat.set_shader_parameter(&"farbe", Color(wish) if not wish.is_empty() else own)
	mat.set_shader_parameter(&"rau", paint.roughness)
	mat.set_shader_parameter(&"metall", paint.metallic)
	paint.next_pass = mat


## The second pass of [param paint], made on first use.
func _pass_of(paint: StandardMaterial3D) -> ShaderMaterial:
	if _mats.has(paint):
		return _mats[paint]
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	for key: StringName in MIRROR:
		mat.set_shader_parameter(key, MIRROR[key])
	if not _size.is_empty():
		var ends := Vector2(-float(_size["vorn"]), -float(_size["hinten"]))
		mat.set_shader_parameter(&"enden", ends)
		mat.set_shader_parameter(&"seite", Vector2(_size["unten"], _size["guertel"]))
		mat.set_shader_parameter(&"scheibe", -float(_size["scheibe"]))
	_mats[paint] = mat
	return mat


## Without a chosen colour: light on dark paint, dark on light paint.
static func _contrast(paint: StandardMaterial3D) -> Color:
	var light := paint.albedo_color.get_luminance() > 0.45
	return NeonPalette.NIGHT_SKY if light else NeonPalette.CITY_GRADE_HIGH
