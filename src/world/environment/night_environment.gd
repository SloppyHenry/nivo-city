class_name NightEnvironment
extends WorldEnvironment
## Night sky, glow, fog and image adjustments.
##
## Applies the graphics and display options on every [signal Settings.changed].
## Base values are constants, calibrated against the look reference.

## Godot's glow is weaker than the reference bloom: the same impression
## needs 1.0 instead of the reference strength 0.8.
const BASE_GLOW_INTENSITY: float = 1.0
## Threshold before the glow: only light sources scatter (lamp heads, neon,
## headlights), not every lamp-lit facade. 0.5 let the lit walls of narrow
## streets glow as well; 0.9 cut off the window glow of the buildings
## entirely. 0.7 lets lit windows bloom again while lamp-lit walls stay below.
const GLOW_THRESHOLD: float = 0.6
## Glow spread: the reference blur (radius 0.35) reaches several levels.
## Index 0 corresponds to level 1 of [Environment.glow_levels].
## Spread: the first levels are stronger than the later ones, because the
## reference puts its blur tightly around the bright cores. Level 1 lowered from 1.0 to 0.9
## against the street blowing out; the wide levels 4–6 kept low so a lamp's halo
## stays close to the lamp instead of fraying far into the sky.
const GLOW_LEVELS: PackedFloat32Array = [0.0, 0.9, 0.75, 0.45, 0.25, 0.12]
## Base haze: Godot mixes the whole image into the glow regardless of the
## threshold. 0.24 laid a milky white veil over narrow streets; with
## the warm glow map 0.16 gives a soft beige haze instead.
const GLOW_BLOOM: float = 0.08
## How strongly the glow is tinted with [constant NeonPalette.CITY_GLOW_TINT].
## Upper limit of the brightness a pixel feeds into the glow. Default 12 let
## a lamp head right in front of the camera flood the whole picture.
const GLOW_LUMINANCE_CAP: float = 2.5
const GLOW_TINT_STRENGTH: float = 0.85
## The reference blends its bloom after the tonemap (UnrealBloomPass).
## Godot's glow is a multi-level blur and blends the result as "Mix" by default
## – that darkens the bright cores. Additive as in the reference.
const GLOW_BLEND_MODE := Environment.GLOW_BLEND_MODE_ADDITIVE
## Depth fog instead of exponential fog: the old value (0.0084 at 0.4) left
## only 8 % visibility after 300 m. The fog rises from the camera to the
## clipping plane ([method ViewRanges.camera_far]) and is full there if
## [code]fog[/code] is at least 0.4 (default); smaller values cap it.
const FOG_AMOUNT_PER_SETTING: float = 2.5
## Depth fog curve (< 1 rises faster up close): city haze within a few
## hundred meters, distant mountains stay readable as a silhouette.
const FOG_DEPTH_CURVE: float = 0.2
## Godot has no hemisphere light. The ambient light is the sum of the
## sky share (0.55 as in the reference) and the fill color (0.35 as in the reference).
## The energy 1.6 brightens the unlit facades next to the lamps,
## which the real lights don't reach.
const AMBIENT_SKY_ENERGY: float = 0.55
const AMBIENT_FILL_ENERGY: float = 0.35
const AMBIENT_ENERGY: float = 0.95
const VOLUMETRIC_DENSITY: float = 0.02
## ACES as in the reference, with its exposure 0.9. The reference clips its
## bright cores (basic materials × 2.6 turn white); Godot's ACES pushes
## the same values below 1.0. The cores in "street_lamps" and "neon_signs" are
## therefore brighter than in the reference – only then does the glow share reach its value.
const TONEMODE := Environment.TONE_MAPPER_ACES
const EXPOSURE: float = 1.0
## Moon position; the light comes from there toward the origin.
const MOON_DIRECTION := Vector3(-120.0, 95.0, -160.0)
const MOON_ENERGY: float = 0.22
## Strength of the warm city glow band at the horizon (sky shader).
const CITY_GLOW_ENERGY: float = 0.35
## Specular share of the moonlight: on the wet ground a full share mirrors the
## moon as a wide white glare over sidewalk and road.
const MOON_SPECULAR: float = 0.08
const SHADOW_DISTANCE_LOW: float = 60.0
const SHADOW_DISTANCE_HIGH: float = 140.0
const SKY_SHADER: Shader = preload("res://assets/shaders/night_sky.gdshader")
## Moon disc: a little smaller, and its brightness just below the glow
## threshold, so it stays a clean disc instead of a blown-out glow ball.
const MOON_SIZE: float = 0.035
const MOON_GLOW: float = 0.85
## The halo around the disc: angle until it reaches zero, and its strength.
## Narrow and faint, a soft rim of light rather than a white patch.
const MOON_HALO: float = 0.12
const MOON_HALO_ENERGY: float = 0.12
## Bright band above the horizon (direction height 0..1) against which
## mountain ridges stand out as a silhouette.
const HORIZON_WIDTH: float = 0.12
## Screen space reflections (option "ssr") for the wet streets: enough steps
## for the long reflections of the neon signs, soft fade at the edges.
const SSR_STEPS: int = 64
const SSR_FADE_IN: float = 0.1
const SSR_FADE_OUT: float = 1.5
const SSR_DEPTH_TOLERANCE: float = 0.3

var _moon: DirectionalLight3D


## Create the environment, connect signals and apply the options.
func _ready() -> void:
	environment = _create_environment()
	_moon = _create_moon()
	add_child(_moon)
	add_child(WeatherView.new())
	Settings.changed.connect(_on_settings_changed)
	apply_settings()


## Night sky, ambient light, glow, fog and adjustment filters.
func _create_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = _create_sky()
	env.background_color = NeonPalette.NIGHT_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = (
		NeonPalette.hdr(NeonPalette.CITY_AMBIENT_SKY, AMBIENT_SKY_ENERGY)
		+ NeonPalette.hdr(NeonPalette.CITY_AMBIENT, AMBIENT_FILL_ENERGY)
	)
	env.ambient_light_energy = AMBIENT_ENERGY
	env.tonemap_mode = TONEMODE
	env.tonemap_exposure = EXPOSURE
	env.glow_enabled = true
	env.glow_blend_mode = GLOW_BLEND_MODE
	env.glow_hdr_threshold = GLOW_THRESHOLD
	env.glow_hdr_luminance_cap = GLOW_LUMINANCE_CAP
	for i: int in GLOW_LEVELS.size():
		env.set_glow_level(i + 1, GLOW_LEVELS[i])
	env.glow_bloom = GLOW_BLOOM
	env.glow_map = WarmGrade.glow_tint()
	env.glow_map_strength = GLOW_TINT_STRENGTH
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 0.0
	env.fog_depth_curve = FOG_DEPTH_CURVE
	env.fog_light_color = NeonPalette.CITY_FOG
	env.fog_sky_affect = 0.0
	env.volumetric_fog_albedo = NeonPalette.CITY_FOG
	env.volumetric_fog_density = VOLUMETRIC_DENSITY
	env.ssr_max_steps = SSR_STEPS
	env.ssr_fade_in = SSR_FADE_IN
	env.ssr_fade_out = SSR_FADE_OUT
	env.ssr_depth_tolerance = SSR_DEPTH_TOLERANCE
	env.adjustment_enabled = true
	env.adjustment_color_correction = WarmGrade.correction_curve()
	return env


## Sky texture from the shader: gradient, voxel clouds, stars and moon disc.
func _create_sky() -> Sky:
	var sky := Sky.new()
	sky.sky_material = make_sky_material()
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	# The drifting clouds use TIME: AUTOMATIC would switch to REALTIME, which
	# needs a 256 px radiance map. QUALITY re-renders the 32 px map instead.
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	return sky


## The shader material with all moon values: disc, halo and cold color.
static func make_sky_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SKY_SHADER
	mat.set_shader_parameter("sky_color", NeonPalette.NIGHT_SKY)
	mat.set_shader_parameter("horizon_color", NeonPalette.HORIZON_GLOW)
	mat.set_shader_parameter("horizon_width", HORIZON_WIDTH)
	mat.set_shader_parameter("city_glow_color", NeonPalette.CITY_SKYGLOW)
	mat.set_shader_parameter("city_glow_energy", CITY_GLOW_ENERGY)
	mat.set_shader_parameter("cloud_color", NeonPalette.CLOUD)
	mat.set_shader_parameter("cloud_rim_color", NeonPalette.CLOUD_RIM)
	mat.set_shader_parameter("star_color", NeonPalette.MOON)
	mat.set_shader_parameter("moon_color", NeonPalette.MOON)
	mat.set_shader_parameter("moon_direction", MOON_DIRECTION.normalized())
	mat.set_shader_parameter("moon_size", MOON_SIZE)
	mat.set_shader_parameter("moon_energy", MOON_GLOW)
	mat.set_shader_parameter("moon_halo", MOON_HALO)
	mat.set_shader_parameter("moon_halo_energy", MOON_HALO_ENERGY)
	return mat


## Neutral cream moonlight with shadows; the orientation is done via the transform.
func _create_moon() -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.name = "MoonLight"
	light.light_color = NeonPalette.CITY_MOON
	light.light_energy = MOON_ENERGY
	light.light_specular = MOON_SPECULAR
	# Two shadow cascades instead of four: enough for 60 m, and every cascade
	# draws the building cells completely.
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	# look_at_from_position() only works once the node is in the tree,
	# so the transform is set directly.
	light.transform = Transform3D.IDENTITY.looking_at(-MOON_DIRECTION, Vector3.UP)
	return light


## Cap of the depth fog for option [code]fog[/code] (0..1).
static func fog_amount(fog: float) -> float:
	return clampf(fog * FOG_AMOUNT_PER_SETTING, 0.0, 1.0)


## Brightness etc. live in "display", so apply on every section.
func _on_settings_changed(_section: StringName) -> void:
	apply_settings()


## Write the graphics and display options to the environment.
func apply_settings() -> void:
	var graphics: GraphicsSettings = Settings.data.graphics
	var display: DisplaySettings = Settings.data.display
	var env: Environment = environment
	env.glow_enabled = graphics.glow > 0.0
	env.glow_intensity = BASE_GLOW_INTENSITY * graphics.glow
	env.fog_enabled = graphics.fog > 0.0
	env.fog_density = fog_amount(graphics.fog)
	env.fog_depth_end = ViewRanges.camera_far(graphics.view_distance)
	env.volumetric_fog_enabled = graphics.volumetric_fog
	env.ssao_enabled = graphics.ssao
	env.ssr_enabled = graphics.ssr
	env.adjustment_brightness = display.brightness
	env.adjustment_contrast = display.contrast
	env.adjustment_saturation = display.saturation
	var shadows: int = graphics.shadows
	_moon.shadow_enabled = shadows != SettingsOptions.Shadows.OFF
	var shadow_distance: float = SHADOW_DISTANCE_LOW
	if shadows == SettingsOptions.Shadows.HIGH:
		shadow_distance = SHADOW_DISTANCE_HIGH
	_moon.directional_shadow_max_distance = shadow_distance
