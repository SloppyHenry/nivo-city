class_name PathTextures
extends RefCounted
## Materials of the forest path, the gravel path and gravel yards: block patterns of
## [TerrainGround] with an uneven rim, trodden tracks and puddles in the rain
## (path_ground.gdshader), from medium light quality down with a straight rim (path_plain).
## [PathMesher] writes the distance from the middle and its direction into the UV.

const SHADER: Shader = preload("res://assets/shaders/path_ground.gdshader")
const PLAIN: Shader = preload("res://assets/shaders/path_plain.gdshader")
## First layers of the patterns (kind * 2, tools/dev/bilder/ground_atlas.py).
const FOREST_LAYER := 14.0
const EARTH_LAYER := 16.0
## Tint: all patterns are equally bright and the moon is bluish. The litter beside the forest path
## looks like the forest floor of the terrain, the trodden earth on it is paler and shows the way.
const FOREST_TONE := Vector3(0.66, 0.64, 0.57)
const TRODDEN_TONE := Vector3(2.8, 2.3, 1.75)
const GRAVEL_TONE := Vector3(1.9, 1.6, 1.25)
## Wheels press the earth of the gravel path down to this share of its brightness.
const WHEEL_SHADE := 0.82
## Wheel tracks of the gravel path: distance from the middle and half width (m).
const WHEELS_AT := 0.75
const WHEELS_WIDE := 0.32
const FEET_WIDE := 0.95


## Forest floor with a trodden middle.
static func forest() -> ShaderMaterial:
	var mat := _material(StreetGraph.road_half(StreetGraph.Class.FOREST))
	mat.set_shader_parameter(&"loose", FOREST_LAYER)
	mat.set_shader_parameter(&"loose_tone", FOREST_TONE)
	mat.set_shader_parameter(&"trodden_tone", TRODDEN_TONE)
	mat.set_shader_parameter(&"track_wide", FEET_WIDE)
	mat.set_shader_parameter(&"track_water", 0.0)
	return mat


## Trodden earth with two wheel tracks.
static func gravel() -> ShaderMaterial:
	var mat := _material(StreetGraph.road_half(StreetGraph.Class.GRAVEL))
	mat.set_shader_parameter(&"loose_tone", GRAVEL_TONE)
	mat.set_shader_parameter(&"trodden_tone", GRAVEL_TONE * WHEEL_SHADE)
	mat.set_shader_parameter(&"track_at", WHEELS_AT)
	mat.set_shader_parameter(&"track_wide", WHEELS_WIDE)
	return mat


## The same earth for a whole yard, without rim and tracks.
static func yard() -> ShaderMaterial:
	var mat := _material(0.0)
	mat.set_shader_parameter(&"loose_tone", GRAVEL_TONE)
	return mat


static func _material(half: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.set_shader_parameter(&"ground_patterns", TerrainGround.PATTERNS)
	mat.set_shader_parameter(&"ground_normals", TerrainGround.NORMALS)
	mat.set_shader_parameter(&"noise_tex", TerrainGround.noise_texture())
	mat.set_shader_parameter(&"half_width", half)
	mat.set_shader_parameter(&"loose", EARTH_LAYER)
	mat.set_shader_parameter(&"trodden", EARTH_LAYER)
	mat.set_shader_parameter(&"sheen", NeonPalette.MOON)
	TerrainGround.follow(mat, SHADER, PLAIN)
	return mat
