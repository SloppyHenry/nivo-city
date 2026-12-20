@tool
class_name NightEnvironment
extends WorldEnvironment
## Night sky, glow, fog and image adjustments.
##
## Applies the graphics and display options on every [signal Settings.changed].
## Base values live in [NightLookConfig] (`resources/config/night_look_default.tres`).

const DEFAULT_LOOK: NightLookConfig = preload("res://resources/config/night_look_default.tres")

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
## the same values below 1.0. The cores in "street_lamps" are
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

## Editable look profile (`night_look_default.tres`); changes update live in the editor.
@export var look: NightLookConfig = DEFAULT_LOOK:
	set(value):
		if look != null and look.changed.is_connected(refresh_look):
			look.changed.disconnect(refresh_look)
		look = value
		if look != null and not look.changed.is_connected(refresh_look):
			look.changed.connect(refresh_look)
		if is_inside_tree():
			refresh_look()

## Editor only: bright daylight inspection light without changing runtime night mode.
@export var editor_daylight: bool = false:
	set(value):
		editor_daylight = value
		if Engine.is_editor_hint() and is_inside_tree():
			_apply_editor_mode()

var _moon: DirectionalLight3D


## Create the environment, connect signals and apply the options.
func _ready() -> void:
	environment = _create_environment()
	var existing := get_node_or_null("MoonLight") as DirectionalLight3D
	if existing != null:
		_moon = existing
		_sync_moon(_moon, _active_look())
	else:
		_moon = _create_moon()
		add_child(_moon)
	if look != null and not look.changed.is_connected(refresh_look):
		look.changed.connect(refresh_look)
	if Engine.is_editor_hint():
		_apply_editor_mode()
		return
	add_child(WeatherView.new())
	Settings.changed.connect(_on_settings_changed)
	apply_settings()


## Active look resource (falls back to [constant DEFAULT_LOOK] if cleared in the Inspector).
func _active_look() -> NightLookConfig:
	return look if look != null else DEFAULT_LOOK


## Re-applies [member look] to sky, environment and moon (live in editor and runtime).
func refresh_look() -> void:
	if environment == null:
		return
	var cfg := _active_look()
	cfg.apply_to_environment(environment)
	if environment.sky != null and environment.sky.sky_material is ShaderMaterial:
		cfg.apply_to_sky(environment.sky.sky_material as ShaderMaterial)
	if is_instance_valid(_moon):
		_sync_moon(_moon, cfg)
	if Engine.is_editor_hint():
		_apply_editor_mode()
	elif is_inside_tree():
		apply_settings()


## Editor viewport helper: optional bright daylight or clean night look with mild fog.
func _apply_editor_mode() -> void:
	if environment == null:
		return
	var cfg := _active_look()
	if editor_daylight:
		environment.ambient_light_color = NeonPalette.MOON
		environment.ambient_light_energy = 1.15
		environment.fog_enabled = false
		environment.glow_enabled = false
		if is_instance_valid(_moon):
			_moon.light_energy = 0.85
		return
	cfg.apply_to_environment(environment)
	environment.glow_enabled = true
	environment.fog_enabled = true
	environment.fog_density = 0.35
	environment.fog_depth_end = 1800.0
	if is_instance_valid(_moon):
		_sync_moon(_moon, cfg)


## Night sky, ambient light, glow, fog and adjustment filters.
func _create_environment() -> Environment:
	var cfg := _active_look()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = _create_sky()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = TONEMODE
	env.glow_enabled = true
	env.glow_blend_mode = GLOW_BLEND_MODE
	env.glow_map = WarmGrade.glow_tint()
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 0.0
	env.fog_sky_affect = 0.0
	env.ssr_max_steps = SSR_STEPS
	env.ssr_fade_in = SSR_FADE_IN
	env.ssr_fade_out = SSR_FADE_OUT
	env.ssr_depth_tolerance = SSR_DEPTH_TOLERANCE
	env.adjustment_enabled = true
	env.adjustment_color_correction = WarmGrade.correction_curve()
	cfg.apply_to_environment(env)
	return env


## Sky texture from the shader: gradient, voxel clouds, stars and moon disc.
func _create_sky() -> Sky:
	var sky := Sky.new()
	var mat := make_sky_material()
	_active_look().apply_to_sky(mat)
	sky.sky_material = mat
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
	# Two shadow cascades instead of four: enough for 60 m, and every cascade
	# draws the building cells completely.
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_blend_splits = true
	light.shadow_bias = 0.05
	light.shadow_normal_bias = 1.5
	_sync_moon(light, _active_look())
	return light


func _sync_moon(light: DirectionalLight3D, cfg: NightLookConfig) -> void:
	light.light_color = cfg.moon_light_color
	light.light_energy = cfg.moon_energy
	light.light_specular = cfg.moon_specular
	var dir := cfg.moon_direction
	if dir.is_zero_approx():
		dir = MOON_DIRECTION
	light.transform = Transform3D.IDENTITY.looking_at(-dir, Vector3.UP)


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
	env.glow_intensity = _active_look().glow_intensity * graphics.glow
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
