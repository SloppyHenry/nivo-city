@tool
class_name NightLookConfig
extends Resource
## Editable look configuration for [NightEnvironment]: sky shader, moon,
## ambient light, glow, tonemapping and fog. Edit in the Godot Inspector
## via `res://resources/config/night_look_default.tres`.

@export_group("Himmel & Mond")
@export var sky_color: Color = NeonPalette.NIGHT_SKY
@export var horizon_color: Color = NeonPalette.HORIZON_GLOW
@export_range(0.01, 0.5, 0.01) var horizon_width: float = 0.12
@export var city_glow_color: Color = NeonPalette.CITY_SKYGLOW
@export_range(0.0, 2.0, 0.05) var city_glow_energy: float = 0.35
@export var cloud_color: Color = NeonPalette.CLOUD
@export var cloud_rim_color: Color = NeonPalette.CLOUD_RIM
@export var moon_color: Color = NeonPalette.MOON
@export var moon_direction: Vector3 = Vector3(-120.0, 95.0, -160.0)
@export_range(0.005, 0.15, 0.005) var moon_size: float = 0.035
@export_range(0.0, 3.0, 0.05) var moon_glow: float = 0.85
@export_range(0.0, 0.5, 0.01) var moon_halo: float = 0.12
@export_range(0.0, 1.0, 0.02) var moon_halo_energy: float = 0.12
@export var moon_light_color: Color = NeonPalette.CITY_MOON
@export_range(0.0, 2.0, 0.02) var moon_energy: float = 0.16
@export_range(0.0, 1.0, 0.02) var moon_specular: float = 0.08

@export_group("Umgebungslicht")
@export var ambient_sky_color: Color = NeonPalette.CITY_AMBIENT_SKY
@export_range(0.0, 2.0, 0.05) var ambient_sky_energy: float = 0.55
@export var ambient_fill_color: Color = NeonPalette.CITY_AMBIENT
@export_range(0.0, 2.0, 0.05) var ambient_fill_energy: float = 0.35
@export_range(0.0, 3.0, 0.02) var ambient_energy: float = 0.42

@export_group("Glow & Tonemapping")
@export_range(0.0, 3.0, 0.05) var glow_intensity: float = 1.25
@export_range(0.0, 2.0, 0.05) var glow_threshold: float = 0.6
@export_range(0.0, 1.0, 0.02) var glow_bloom: float = 0.08
@export_range(0.5, 12.0, 0.1) var glow_luminance_cap: float = 2.5
@export_range(0.0, 1.0, 0.05) var glow_tint_strength: float = 0.85
@export var glow_levels: PackedFloat32Array = PackedFloat32Array([0.0, 0.9, 0.75, 0.45, 0.25, 0.12])
@export_range(0.2, 2.5, 0.05) var tonemap_exposure: float = 1.0

@export_group("Nebel")
@export var fog_color: Color = NeonPalette.CITY_FOG
@export_range(0.05, 2.0, 0.05) var fog_depth_curve: float = 0.2
## Thin, so nothing far away is swallowed; the light colour of the mist makes up for it.
@export_range(0.0, 0.1, 0.001) var volumetric_density: float = 0.002
@export var volumetric_albedo: Color = NeonPalette.LAMP_WARM


## Writes sky, cloud and moon uniforms to [param mat].
func apply_to_sky(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("sky_color", sky_color)
	mat.set_shader_parameter("horizon_color", horizon_color)
	mat.set_shader_parameter("horizon_width", horizon_width)
	mat.set_shader_parameter("city_glow_color", city_glow_color)
	mat.set_shader_parameter("city_glow_energy", city_glow_energy)
	mat.set_shader_parameter("cloud_color", cloud_color)
	mat.set_shader_parameter("cloud_rim_color", cloud_rim_color)
	mat.set_shader_parameter("star_color", moon_color)
	mat.set_shader_parameter("moon_color", moon_color)
	var dir := moon_direction.normalized()
	if dir.is_zero_approx():
		dir = Vector3(-120.0, 95.0, -160.0).normalized()
	mat.set_shader_parameter("moon_direction", dir)
	mat.set_shader_parameter("moon_size", moon_size)
	mat.set_shader_parameter("moon_energy", moon_glow)
	mat.set_shader_parameter("moon_halo", moon_halo)
	mat.set_shader_parameter("moon_halo_energy", moon_halo_energy)


## Applies ambient, glow, tonemapping and fog properties to [param env].
func apply_to_environment(env: Environment) -> void:
	env.background_color = sky_color
	env.ambient_light_color = (
		NeonPalette.hdr(ambient_sky_color, ambient_sky_energy)
		+ NeonPalette.hdr(ambient_fill_color, ambient_fill_energy)
	)
	env.ambient_light_energy = ambient_energy
	env.tonemap_exposure = tonemap_exposure
	env.glow_intensity = glow_intensity
	env.glow_hdr_threshold = glow_threshold
	env.glow_hdr_luminance_cap = glow_luminance_cap
	for i: int in glow_levels.size():
		env.set_glow_level(i + 1, glow_levels[i])
	env.glow_bloom = glow_bloom
	env.glow_map_strength = glow_tint_strength
	env.fog_depth_curve = fog_depth_curve
	env.fog_light_color = fog_color
	env.volumetric_fog_albedo = volumetric_albedo
	env.volumetric_fog_density = volumetric_density
	# The mist lights the street only; on the sky it would tint the night red.
	env.volumetric_fog_sky_affect = 0.0
