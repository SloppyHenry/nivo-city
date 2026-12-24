class_name CarVinyl
extends RefCounted
## Second pass over the paint (body and painted parts) of a tuned car: the finishes a plain
## material can't show ([constant COATS]) and the vinyls, drawn in the car's frame in the same
## small blocks on every car. Sizes come from the car's fit data ([CarParts]). Matt
## paint without a vinyl has no second pass.

const SHADER: Shader = preload("res://assets/shaders/car_vinyl.gdshader")
## Offset of a part in the car's frame, so a pattern runs across doors and hood.
const OFFSET := &"versatz"
## All drawn motifs, one brightness per colour (tools/tuning/vinyls.py).
const ATLAS := "res://assets/textures/vinyls/atlas.png"
## Layer kinds of the shader besides the old patterns 1 to 5.
const MOTIF := 10
const LETTERS := 11
## Lettering: most metres per pixel for words and numbers on the side, and how much shorter than
## the wheelbase a word is, so no wheel arch cuts it.
const WORD_M := 0.03
const NUMBER_M := 0.04
const WHEEL_ROOM := 0.8
## First finish ([constant CarLook.FINISH_ROUGH]) that is drawn here: all but matt.
const COATS := 1
## What shiny paint reflects at any time: night sky, city lights, street.
const MIRROR: Dictionary = {
	&"himmel": NeonPalette.AMBIENT_SKY,
	&"dunst": NeonPalette.MOON,
	&"strasse": NeonPalette.CITY_SKYGLOW,
	&"licht_warm": NeonPalette.WINDOW_WARM,
	&"licht_kalt": NeonPalette.NEON_CYAN,
	&"licht_pink": NeonPalette.NEON_PINK,
}

## Tint -> chrome material, at most this many while colours are mixed.
const MAX_CHROME := 32
static var _chrome: Dictionary = {}
static var _atlas: Texture2D = null

## Paint -> its second pass.
var _mats: Dictionary = {}
var _size: Dictionary = {}


func setup(typ: StringName) -> void:
	_size = CarParts.fit_of(typ).get("masse", {})


## [constant ATLAS], loaded with the first car that needs it.
static func atlas() -> Texture2D:
	if _atlas == null:
		_atlas = load(ATLAS) as Texture2D
	return _atlas


## Tells [param mi] below [param scene] where it sits (doors, hood and boot lid closed).
static func place(mi: MeshInstance3D, scene: Node3D) -> void:
	var at := Vector3.ZERO
	var node: Node = mi
	while node != null and node != scene:
		at += (node as Node3D).position
		node = node.get_parent()
	mi.set_instance_shader_parameter(OFFSET, at)


## Chrome in colour [param tint] as the only material of a part (rims), shared by all of them.
static func chrome(tint: Color) -> ShaderMaterial:
	if not _chrome.has(tint):
		if _chrome.size() >= MAX_CHROME:
			_chrome.clear()  # the parts keep theirs
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		for key: StringName in MIRROR:
			mat.set_shader_parameter(key, MIRROR[key])
		mat.set_shader_parameter(&"finish", CarLook.FINISH_ROUGH.size() - 1)
		mat.set_shader_parameter(&"rad", true)
		mat.set_shader_parameter(&"grund", tint)
		mat.set_shader_parameter(&"rau", CarLook.FINISH_ROUGH[-1])
		mat.set_shader_parameter(&"metall", CarLook.FINISH_METAL[-1])
		_chrome[tint] = mat
	return _chrome[tint]


## Lays [param finish] and the vinyl of [param plan] over [param paint] or takes them off.
func apply(plan: Dictionary, finish: int, paint: StandardMaterial3D) -> void:
	if paint == null:
		return
	var layers := VinylList.layers(plan) if not _size.is_empty() else ([] as Array[Dictionary])
	if layers.is_empty() and finish < COATS:
		paint.next_pass = null
		return
	var mat := _pass_of(paint)
	mat.set_shader_parameter(&"finish", finish)
	mat.set_shader_parameter(&"grund", paint.albedo_color)
	_lay(mat, layers, _contrast(paint))
	mat.set_shader_parameter(&"rau", paint.roughness)
	mat.set_shader_parameter(&"metall", paint.metallic)
	paint.next_pass = mat


## Hands [param layers] ([method VinylList.layers]) to the shader; [param own] is the colour of
## patterns without one.
func _lay(mat: ShaderMaterial, layers: Array[Dictionary], own: Color) -> void:
	var kinds := PackedInt32Array([0, 0, 0])
	var colours := PackedColorArray()
	var corner := PackedVector4Array()
	var first := PackedVector4Array()
	var second := PackedVector4Array()
	var at := PackedVector4Array()
	for i: int in kinds.size():
		var l: Dictionary = layers[i] if i < layers.size() else {}
		var signs: Array = l.get("zeichen", [])
		kinds[i] = int(l.get("art", 0))
		for wish: String in l.get("farben", ["", "", ""]):
			colours.append(own if wish.is_empty() else Color(wish))
		corner.append(l.get("ecke", Vector4.ZERO))
		first.append(signs[0] if signs.size() > 0 else Vector4.ZERO)
		second.append(signs[1] if signs.size() > 1 else Vector4.ZERO)
		var place: Vector2 = l.get("an", Vector2.ZERO)
		var metres := _letter_size(first[i], second[i], bool(l.get("zahl", false)))
		at.append(Vector4(place.x, place.y, metres.x, metres.y))
	mat.set_shader_parameter(&"lage_art", kinds)
	mat.set_shader_parameter(&"farben", colours)
	mat.set_shader_parameter(&"lage_ecke", corner)
	mat.set_shader_parameter(&"zeichen_1", first)
	mat.set_shader_parameter(&"zeichen_2", second)
	mat.set_shader_parameter(&"zeichen_an", at)


## Metres per pixel of lettering on the side (x) and on the hood (y).
func _letter_size(a: Vector4, b: Vector4, number: bool) -> Vector2:
	var wide := maxf(1.0, a.z + (b.z + 1.0 if b.z > 0.0 else 0.0))
	var room: float = float(_size["guertel"]) - float(_size["unten"])
	var between: float = float(_size["radstand_v"]) - float(_size["radstand_h"]) - WHEEL_ROOM
	var side := NUMBER_M if number else minf(WORD_M, between / wide)
	var hood := minf(NUMBER_M, float(_size["breite"]) * 0.75 / wide)
	return Vector2(minf(side, room * 0.85 / maxf(1.0, a.w)), hood)


## The second pass of [param paint], made on first use.
func _pass_of(paint: StandardMaterial3D) -> ShaderMaterial:
	if _mats.has(paint):
		return _mats[paint]
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	for key: StringName in MIRROR:
		mat.set_shader_parameter(key, MIRROR[key])
	mat.set_shader_parameter(&"atlas", atlas())
	if not _size.is_empty():
		mat.set_shader_parameter(&"breite", float(_size["breite"]))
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
