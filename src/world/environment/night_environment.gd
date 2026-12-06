class_name NightEnvironment
extends WorldEnvironment
## Night sky, glow, fog and image adjustments.
##
## Applies the graphics and display options on every [signal Settings.changed].
## Base values are constants, calibrated against the look reference.

## Godot's glow is weaker than the reference bloom: the same impression
## needs 1.0 instead of the reference strength 0.8.
const BASE_GLOW_INTENSITY: float = 1.0
## Threshold before the glow: the reference glowed from 0.72; Godot kicks in earlier
## because its glow share per pixel is smaller. 0.5: so the lamp head
## glows in the overview too.
const GLOW_THRESHOLD: float = 0.5
## Glow spread: the reference blur (radius 0.35) reaches several levels.
## Index 0 corresponds to level 1 of [Environment.glow_levels].
## Spread: the first levels are stronger than the later ones, because the
## reference puts its blur tightly around the bright cores. Level 1 lowered from 1.0 to 0.9
## against the street blowing out.
const GLOW_LEVELS: PackedFloat32Array = [0.0, 0.9, 0.7, 0.45, 0.3, 0.2]
## Wide base haze like the reference's UnrealBloom pass. Godot puts the
## haze over the whole image – too wide; 0.35 brightened the street along the corridor,
## hence 0.24.
const GLOW_BLOOM: float = 0.24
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
## The energy 2.1 brightens the unlit facades next to the lamps,
## which the real lights don't reach.
const AMBIENT_SKY_ENERGY: float = 0.55
const AMBIENT_FILL_ENERGY: float = 0.35
const AMBIENT_ENERGY: float = 2.1
const VOLUMETRIC_DENSITY: float = 0.02
## ACES as in the reference, with its exposure 0.9. The reference clips its
## bright cores (basic materials × 2.6 turn white); Godot's ACES pushes
## the same values below 1.0. The cores in "street_lamps" and "neon_signs" are
## therefore brighter than in the reference – only then does the glow share reach its value.
const TONEMODE := Environment.TONE_MAPPER_ACES
const EXPOSURE: float = 0.9
## Moon position; the light comes from there toward the origin.
const MOON_DIRECTION := Vector3(-120.0, 95.0, -160.0)
const MOON_ENERGY: float = 0.45
const SHADOW_DISTANCE_LOW: float = 60.0
const SHADOW_DISTANCE_HIGH: float = 140.0
const SKY_SHADER: Shader = preload("res://assets/shaders/night_sky.gdshader")
const MOON_SIZE: float = 0.05
const MOON_GLOW: float = 1.4
## The halo around the disc: angle until it reaches zero, and its strength.
const MOON_HALO: float = 0.22
const MOON_HALO_ENERGY: float = 0.35
## Bright band above the horizon (direction height 0..1) against which
## mountain ridges stand out as a silhouette.
const HORIZON_WIDTH: float = 0.12

var _moon: DirectionalLight3D


## Create the environment, connect signals and apply the options.
func _ready() -> void:
	environment = _create_environment()
	_moon = _create_moon()
	add_child(_moon)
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
		NeonPalette.hdr(NeonPalette.AMBIENT_SKY, AMBIENT_SKY_ENERGY)
		+ NeonPalette.hdr(NeonPalette.AMBIENT, AMBIENT_FILL_ENERGY)
	)
	env.ambient_light_energy = AMBIENT_ENERGY
	env.tonemap_mode = TONEMODE
	env.tonemap_exposure = EXPOSURE
	env.glow_enabled = true
	env.glow_blend_mode = GLOW_BLEND_MODE
	env.glow_hdr_threshold = GLOW_THRESHOLD
	for i: int in GLOW_LEVELS.size():
		env.set_glow_level(i + 1, GLOW_LEVELS[i])
	env.glow_bloom = GLOW_BLOOM
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 0.0
	env.fog_depth_curve = FOG_DEPTH_CURVE
	env.fog_light_color = NeonPalette.FOG
	env.fog_sky_affect = 0.0
	env.volumetric_fog_albedo = NeonPalette.FOG
	env.volumetric_fog_density = VOLUMETRIC_DENSITY
	env.adjustment_enabled = true
	return env


## Sky texture from the shader: gradient, stars and moon disc.
func _create_sky() -> Sky:
	var sky := Sky.new()
	sky.sky_material = make_sky_material()
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	return sky


## The shader material with all moon values: disc, halo and cold color.
static func make_sky_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SKY_SHADER
	mat.set_shader_parameter("sky_color", NeonPalette.NIGHT_SKY)
	mat.set_shader_parameter("horizon_color", NeonPalette.HORIZON_GLOW)
	mat.set_shader_parameter("horizon_width", HORIZON_WIDTH)
	mat.set_shader_parameter("star_color", NeonPalette.MOON)
	mat.set_shader_parameter("moon_color", NeonPalette.MOON)
	mat.set_shader_parameter("moon_direction", MOON_DIRECTION.normalized())
	mat.set_shader_parameter("moon_size", MOON_SIZE)
	mat.set_shader_parameter("moon_energy", MOON_GLOW)
	mat.set_shader_parameter("moon_halo", MOON_HALO)
	mat.set_shader_parameter("moon_halo_energy", MOON_HALO_ENERGY)
	return mat


## Cool moonlight with shadows; the orientation is done via the transform.
func _create_moon() -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.name = "MoonLight"
	light.light_color = NeonPalette.MOON
	light.light_energy = MOON_ENERGY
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
