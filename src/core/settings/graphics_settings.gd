class_name GraphicsSettings
extends RefCounted
## Graphics options (section "graphics"). Pure data, no engine or rendering calls.

const SECTION: String = "graphics"

const DEFAULT_PRESET: int = SettingsOptions.Preset.HIGH
const DEFAULT_RENDER_HEIGHT: int = 360
const DEFAULT_GLOW: float = 1.0
const DEFAULT_FOG: float = 0.4
const DEFAULT_VOLUMETRIC_FOG: bool = false
const DEFAULT_LIGHT_QUALITY: int = SettingsOptions.Quality.HIGH
const DEFAULT_SHADOWS: int = SettingsOptions.Shadows.LOW
const DEFAULT_SSAO: bool = true
const DEFAULT_SSR: bool = false
const DEFAULT_VIEW_DISTANCE: int = SettingsOptions.ViewDistance.FAR
const DEFAULT_CITIZEN_DENSITY: float = 1.0
const DEFAULT_TRAFFIC_DENSITY: float = 1.0
const DEFAULT_FOV: int = 75
const DEFAULT_SCANLINES: bool = false
const DEFAULT_FIGURE_STYLE: int = SettingsOptions.FigureStyle.VOXEL

var _preset: int = DEFAULT_PRESET
var _render_height: int = DEFAULT_RENDER_HEIGHT
var _glow: float = DEFAULT_GLOW
var _fog: float = DEFAULT_FOG
var _volumetric_fog: bool = DEFAULT_VOLUMETRIC_FOG
var _light_quality: int = DEFAULT_LIGHT_QUALITY
var _shadows: int = DEFAULT_SHADOWS
var _ssao: bool = DEFAULT_SSAO
var _ssr: bool = DEFAULT_SSR
var _view_distance: int = DEFAULT_VIEW_DISTANCE
var _citizen_density: float = DEFAULT_CITIZEN_DENSITY
var _traffic_density: float = DEFAULT_TRAFFIC_DENSITY
var _fov: int = DEFAULT_FOV
var _scanlines: bool = DEFAULT_SCANLINES
var _figure_style: int = DEFAULT_FIGURE_STYLE

## Graphics preset; CUSTOM is kept, other values are clamped.
var preset: SettingsOptions.Preset:
	get:
		return _preset
	set(value):
		if SettingsOptions.PRESET_VALUES.has(value):
			_preset = value
		else:
			_preset = DEFAULT_PRESET

## Internal render height only from the given list, otherwise 360.
var render_height: int:
	get:
		return _render_height
	set(value):
		_render_height = (
			value if SettingsOptions.RENDER_HEIGHTS.has(value) else DEFAULT_RENDER_HEIGHT
		)

## Glow strength in the range 0.0 to 2.0.
var glow: float:
	get:
		return _glow
	set(value):
		_glow = clampf(value, 0.0, 2.0)

## Fog strength in the range 0.0 to 1.0.
var fog: float:
	get:
		return _fog
	set(value):
		_fog = clampf(value, 0.0, 1.0)

## Volumetric fog on or off.
var volumetric_fog: bool:
	get:
		return _volumetric_fog
	set(value):
		_volumetric_fog = value

## Light quality (clamped to the list, otherwise default).
var light_quality: SettingsOptions.Quality:
	get:
		return _light_quality
	set(value):
		if SettingsOptions.QUALITY_VALUES.has(value):
			_light_quality = value
		else:
			_light_quality = DEFAULT_LIGHT_QUALITY

## Shadow quality (clamped to the list, otherwise default).
var shadows: SettingsOptions.Shadows:
	get:
		return _shadows
	set(value):
		if SettingsOptions.SHADOWS_VALUES.has(value):
			_shadows = value
		else:
			_shadows = DEFAULT_SHADOWS

## Ambient occlusion (SSAO) on or off.
var ssao: bool:
	get:
		return _ssao
	set(value):
		_ssao = value

## Screen-space reflections (SSR) on or off.
var ssr: bool:
	get:
		return _ssr
	set(value):
		_ssr = value

## View distance (clamped to the list, otherwise default).
var view_distance: SettingsOptions.ViewDistance:
	get:
		return _view_distance
	set(value):
		if SettingsOptions.VIEW_DISTANCE_VALUES.has(value):
			_view_distance = value
		else:
			_view_distance = DEFAULT_VIEW_DISTANCE

## Citizen density in the range 0.25 to 1.0.
var citizen_density: float:
	get:
		return _citizen_density
	set(value):
		_citizen_density = clampf(value, 0.25, 1.0)

## Traffic density in the range 0.25 to 1.0.
var traffic_density: float:
	get:
		return _traffic_density
	set(value):
		_traffic_density = clampf(value, 0.25, 1.0)

## Field of view in degrees, 60 to 100.
var fov: int:
	get:
		return _fov
	set(value):
		_fov = clampi(value, 60, 100)

## Scanlines as a pixel filter on or off.
var scanlines: bool:
	get:
		return _scanlines
	set(value):
		_scanlines = value

## Character style: classic voxel figures or smooth 3D figures (NivopixelV2).
var figure_style: SettingsOptions.FigureStyle:
	get:
		return _figure_style
	set(value):
		if SettingsOptions.FIGURE_STYLE_VALUES.has(value):
			_figure_style = value
		else:
			_figure_style = DEFAULT_FIGURE_STYLE


## Writes all values of this section to the ConfigFile.
func write_to(cfg: ConfigFile) -> void:
	cfg.set_value(SECTION, "preset", preset)
	cfg.set_value(SECTION, "render_height", render_height)
	cfg.set_value(SECTION, "glow", glow)
	cfg.set_value(SECTION, "fog", fog)
	cfg.set_value(SECTION, "volumetric_fog", volumetric_fog)
	cfg.set_value(SECTION, "light_quality", light_quality)
	cfg.set_value(SECTION, "shadows", shadows)
	cfg.set_value(SECTION, "ssao", ssao)
	cfg.set_value(SECTION, "ssr", ssr)
	cfg.set_value(SECTION, "view_distance", view_distance)
	cfg.set_value(SECTION, "citizen_density", citizen_density)
	cfg.set_value(SECTION, "traffic_density", traffic_density)
	cfg.set_value(SECTION, "fov", fov)
	cfg.set_value(SECTION, "scanlines", scanlines)
	cfg.set_value(SECTION, "figure_style", figure_style)


## Reads the values. Missing or wrongly typed values give the default.
func read_from(cfg: ConfigFile) -> void:
	preset = ConfigReader.read_enum(
		cfg, SECTION, "preset", DEFAULT_PRESET, SettingsOptions.PRESET_VALUES
	)
	render_height = ConfigReader.read_enum(
		cfg, SECTION, "render_height", DEFAULT_RENDER_HEIGHT, SettingsOptions.RENDER_HEIGHTS
	)
	glow = ConfigReader.read_float(cfg, SECTION, "glow", DEFAULT_GLOW)
	fog = ConfigReader.read_float(cfg, SECTION, "fog", DEFAULT_FOG)
	volumetric_fog = ConfigReader.read_bool(cfg, SECTION, "volumetric_fog", DEFAULT_VOLUMETRIC_FOG)
	light_quality = ConfigReader.read_enum(
		cfg, SECTION, "light_quality", DEFAULT_LIGHT_QUALITY, SettingsOptions.QUALITY_VALUES
	)
	shadows = ConfigReader.read_enum(
		cfg, SECTION, "shadows", DEFAULT_SHADOWS, SettingsOptions.SHADOWS_VALUES
	)
	ssao = ConfigReader.read_bool(cfg, SECTION, "ssao", DEFAULT_SSAO)
	ssr = ConfigReader.read_bool(cfg, SECTION, "ssr", DEFAULT_SSR)
	view_distance = ConfigReader.read_enum(
		cfg, SECTION, "view_distance", DEFAULT_VIEW_DISTANCE, SettingsOptions.VIEW_DISTANCE_VALUES
	)
	citizen_density = ConfigReader.read_float(
		cfg, SECTION, "citizen_density", DEFAULT_CITIZEN_DENSITY
	)
	traffic_density = ConfigReader.read_float(
		cfg, SECTION, "traffic_density", DEFAULT_TRAFFIC_DENSITY
	)
	fov = ConfigReader.read_int(cfg, SECTION, "fov", DEFAULT_FOV)
	scanlines = ConfigReader.read_bool(cfg, SECTION, "scanlines", DEFAULT_SCANLINES)
	figure_style = ConfigReader.read_enum(
		cfg, SECTION, "figure_style", DEFAULT_FIGURE_STYLE, SettingsOptions.FIGURE_STYLE_VALUES
	)


## Resets all values to default.
func reset() -> void:
	preset = DEFAULT_PRESET
	render_height = DEFAULT_RENDER_HEIGHT
	glow = DEFAULT_GLOW
	fog = DEFAULT_FOG
	volumetric_fog = DEFAULT_VOLUMETRIC_FOG
	light_quality = DEFAULT_LIGHT_QUALITY
	shadows = DEFAULT_SHADOWS
	ssao = DEFAULT_SSAO
	ssr = DEFAULT_SSR
	view_distance = DEFAULT_VIEW_DISTANCE
	citizen_density = DEFAULT_CITIZEN_DENSITY
	traffic_density = DEFAULT_TRAFFIC_DENSITY
	fov = DEFAULT_FOV
	scanlines = DEFAULT_SCANLINES
	figure_style = DEFAULT_FIGURE_STYLE


## Returns an independent copy.
func duplicate_settings() -> GraphicsSettings:
	var copy := GraphicsSettings.new()
	copy.preset = preset
	copy.render_height = render_height
	copy.glow = glow
	copy.fog = fog
	copy.volumetric_fog = volumetric_fog
	copy.light_quality = light_quality
	copy.shadows = shadows
	copy.ssao = ssao
	copy.ssr = ssr
	copy.view_distance = view_distance
	copy.citizen_density = citizen_density
	copy.traffic_density = traffic_density
	copy.fov = fov
	copy.scanlines = scanlines
	copy.figure_style = figure_style
	return copy
