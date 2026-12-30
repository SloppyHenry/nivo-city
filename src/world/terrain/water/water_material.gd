class_name WaterMaterial
extends ShaderMaterial
## Material of a water surface. Simple (sky, direct lights, depth, pictured surroundings) by
## default; full (screen space reflections and refraction) with the graphics option `ssr` at
## `light_quality` ultra, because it costs far more and looks only a little better. [constant NEW_WATER]
## switches back to the old unlit water.

enum Kind { RIVER, LAKE, BASIN, CITY }

const NEW_WATER := true
const OLD: Shader = preload("res://src/world/terrain/water/water.gdshader")
const SIMPLE: Shader = preload("res://src/world/terrain/water/water_simple.gdshader")
const FULL: Shader = preload("res://src/world/terrain/water/water_full.gdshader")
## Size of the wave texture in px; it repeats without a seam.
const WAVE_SIZE := 256
## Drawn before all other see-through things: mist, falls and light halos lie on top of it.
const PRIORITY := -1

## Look in use; starts as [constant NEW_WATER], changed only to compare both in one run
## (then emit `Settings.changed`).
static var fresh := NEW_WATER

## Lowest `light_quality` for the full water; the comparison run lowers it.
static var full_from: int = SettingsOptions.Quality.ULTRA

static var _waves: WeakRef

var kind: Kind


func _init(water_kind: Kind = Kind.LAKE) -> void:
	kind = water_kind
	set_shader_parameter(&"deep_color", NeonPalette.WATER)
	set_shader_parameter(&"shallow_color", NeonPalette.WATER.lerp(NeonPalette.WATER_SPARK, 0.12))
	set_shader_parameter(&"spark_color", NeonPalette.WATER_SPARK)
	set_shader_parameter(&"glow_color", NeonPalette.WATER_SPARK)
	set_shader_parameter(&"foam_color", NeonPalette.WATER_SPARK.lerp(NeonPalette.MOON, 0.5))
	set_shader_parameter(&"flow", 1.0 if kind == Kind.RIVER else 0.0)
	set_shader_parameter(&"sky_color", NeonPalette.WATER_SPARK)
	set_shader_parameter(&"has_bed", kind != Kind.CITY)
	set_shader_parameter(&"waves", _wave_texture())
	Settings.changed.connect(_on_settings_changed)
	refresh()


## The city water ends where a map has a sea of its own ([param mask] of [GroundCut]).
func leave_out(mask: Dictionary) -> void:
	var box: Dictionary = mask.get("sea_box", {})
	set_shader_parameter(&"sea_cells", mask.get("sea"))
	set_shader_parameter(&"sea_origin", box.get("origin", Vector2.ZERO))
	set_shader_parameter(&"sea_size", box.get("size", Vector2.ZERO))


## Chooses the shader for [member fresh] and the graphics option.
func refresh() -> void:
	if not fresh:
		shader = OLD
		render_priority = 0
		return
	var g := Settings.data.graphics
	shader = FULL if g.ssr and g.light_quality >= full_from else SIMPLE
	render_priority = PRIORITY - (1 if kind == Kind.BASIN else 0)


func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		refresh()


## Wave normals shared by all waters, alive as long as one of them is.
static func _wave_texture() -> NoiseTexture2D:
	var known: Variant = _waves.get_ref() if _waves != null else null
	if known != null:
		return known
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.022
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.45
	var tex := NoiseTexture2D.new()
	tex.width = WAVE_SIZE
	tex.height = WAVE_SIZE
	tex.seamless = true
	tex.seamless_blend_skirt = 0.3
	tex.as_normal_map = true
	tex.bump_strength = 6.0
	tex.noise = noise
	_waves = weakref(tex)
	return tex
