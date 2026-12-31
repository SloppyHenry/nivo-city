class_name DisplaySettings
extends RefCounted
## Display options (section "display"). Pure data, no DisplayServer calls.

const SECTION: String = "display"

const DEFAULT_WINDOW_MODE: int = SettingsOptions.WindowMode.WINDOWED
const DEFAULT_SCREEN: int = -1
const DEFAULT_RESOLUTION: Vector2i = Vector2i(1280, 720)
const DEFAULT_VSYNC: int = SettingsOptions.VSync.ENABLED
const DEFAULT_MAX_FPS: int = -1
const DEFAULT_SHOW_FPS: bool = false
const DEFAULT_HUD_STYLE: int = SettingsOptions.HudStyle.GEDAEMPFT
const DEFAULT_SHOW_ROUTE_BAND: bool = true
const DEFAULT_SHOW_SPEEDOMETER: bool = true
const DEFAULT_SPEEDOMETER_STYLE: String = SpeedoStyles.DEFAULT
const DEFAULT_REDUCE_FLASHING: bool = false
const DEFAULT_LANGUAGE: String = SettingsOptions.DEFAULT_LANGUAGE
const DEFAULT_BRIGHTNESS: float = 1.0
const DEFAULT_CONTRAST: float = 1.0
const DEFAULT_SATURATION: float = 1.0

var _window_mode: int = DEFAULT_WINDOW_MODE
var _screen: int = DEFAULT_SCREEN
var _resolution: Vector2i = DEFAULT_RESOLUTION
var _vsync: int = DEFAULT_VSYNC
var _max_fps: int = DEFAULT_MAX_FPS
var _show_fps: bool = DEFAULT_SHOW_FPS
var _hud_style: int = DEFAULT_HUD_STYLE
var _show_route_band: bool = DEFAULT_SHOW_ROUTE_BAND
var _show_speedometer: bool = DEFAULT_SHOW_SPEEDOMETER
var _speedometer_style: String = DEFAULT_SPEEDOMETER_STYLE
var _reduce_flashing: bool = DEFAULT_REDUCE_FLASHING
var _language: String = DEFAULT_LANGUAGE
var _brightness: float = DEFAULT_BRIGHTNESS
var _contrast: float = DEFAULT_CONTRAST
var _saturation: float = DEFAULT_SATURATION

## Window mode (clamped to the list, otherwise default).
var window_mode: SettingsOptions.WindowMode:
	get:
		return _window_mode
	set(value):
		if SettingsOptions.WINDOW_MODE_VALUES.has(value):
			_window_mode = value
		else:
			_window_mode = DEFAULT_WINDOW_MODE

## Screen index (-1 = automatic, otherwise >= 0).
var screen: int:
	get:
		return _screen
	set(value):
		_screen = value if value >= -1 else DEFAULT_SCREEN

## Window size only from the given list, otherwise default.
var resolution: Vector2i:
	get:
		return _resolution
	set(value):
		_resolution = value if SettingsOptions.RESOLUTIONS.has(value) else DEFAULT_RESOLUTION

## VSync selection (clamped to the list, otherwise default).
var vsync: SettingsOptions.VSync:
	get:
		return _vsync
	set(value):
		if SettingsOptions.VSYNC_VALUES.has(value):
			_vsync = value
		else:
			_vsync = DEFAULT_VSYNC

## FPS limit only from the given list, otherwise -1.
var max_fps: int:
	get:
		return _max_fps
	set(value):
		_max_fps = value if SettingsOptions.FPS_LIMITS.has(value) else DEFAULT_MAX_FPS

## FPS counter on screen on or off.
var show_fps: bool:
	get:
		return _show_fps
	set(value):
		_show_fps = value

## Look of the in-game HUD (clamped to the list, otherwise default).
var hud_style: SettingsOptions.HudStyle:
	get:
		return _hud_style
	set(value):
		if SettingsOptions.HUD_STYLE_VALUES.has(value):
			_hud_style = value
		else:
			_hud_style = DEFAULT_HUD_STYLE

## Navigation route as a glowing line on the road ([MobilView]); minimap and map show it anyway.
var show_route_band: bool:
	get:
		return _show_route_band
	set(value):
		_show_route_band = value

## Speed and battery on the screen while driving.
var speedometer_style: String:
	get:
		return _speedometer_style
	set(value):
		_speedometer_style = value if SpeedoStyles.IDS.has(value) else DEFAULT_SPEEDOMETER_STYLE

var show_speedometer: bool:
	get:
		return _show_speedometer
	set(value):
		_show_speedometer = value

## No flashing light: strobes and beats of a light show become a slow swell ([LightShow]).
var reduce_flashing: bool:
	get:
		return _reduce_flashing
	set(value):
		_reduce_flashing = value

## Language code for building lettering and neon signs (takes effect on restart).
var language: String:
	get:
		return _language
	set(value):
		if SettingsOptions.LANGUAGES.has(value):
			_language = value
		else:
			_language = DEFAULT_LANGUAGE

## Brightness in the range 0.5 to 1.5.
var brightness: float:
	get:
		return _brightness
	set(value):
		_brightness = clampf(value, 0.5, 1.5)

## Contrast in the range 0.5 to 1.5.
var contrast: float:
	get:
		return _contrast
	set(value):
		_contrast = clampf(value, 0.5, 1.5)

## Saturation in the range 0.0 to 2.0.
var saturation: float:
	get:
		return _saturation
	set(value):
		_saturation = clampf(value, 0.0, 2.0)


## Writes all values of this section to the ConfigFile.
func write_to(cfg: ConfigFile) -> void:
	cfg.set_value(SECTION, "window_mode", window_mode)
	cfg.set_value(SECTION, "screen", screen)
	cfg.set_value(SECTION, "resolution", resolution)
	cfg.set_value(SECTION, "vsync", vsync)
	cfg.set_value(SECTION, "max_fps", max_fps)
	cfg.set_value(SECTION, "show_fps", show_fps)
	cfg.set_value(SECTION, "hud_style", hud_style)
	cfg.set_value(SECTION, "show_route_band", show_route_band)
	cfg.set_value(SECTION, "show_speedometer", show_speedometer)
	cfg.set_value(SECTION, "speedometer_style", speedometer_style)
	cfg.set_value(SECTION, "reduce_flashing", reduce_flashing)
	cfg.set_value(SECTION, "language", language)
	cfg.set_value(SECTION, "brightness", brightness)
	cfg.set_value(SECTION, "contrast", contrast)
	cfg.set_value(SECTION, "saturation", saturation)


## Reads the values. Missing or wrongly typed values give the default.
func read_from(cfg: ConfigFile) -> void:
	window_mode = ConfigReader.read_enum(
		cfg, SECTION, "window_mode", DEFAULT_WINDOW_MODE, SettingsOptions.WINDOW_MODE_VALUES
	)
	screen = ConfigReader.read_int(cfg, SECTION, "screen", DEFAULT_SCREEN)
	resolution = ConfigReader.read_vector2i(
		cfg, SECTION, "resolution", DEFAULT_RESOLUTION, SettingsOptions.RESOLUTIONS
	)
	vsync = ConfigReader.read_enum(
		cfg, SECTION, "vsync", DEFAULT_VSYNC, SettingsOptions.VSYNC_VALUES
	)
	max_fps = ConfigReader.read_enum(
		cfg, SECTION, "max_fps", DEFAULT_MAX_FPS, SettingsOptions.FPS_LIMITS
	)
	show_fps = ConfigReader.read_bool(cfg, SECTION, "show_fps", DEFAULT_SHOW_FPS)
	hud_style = ConfigReader.read_enum(
		cfg, SECTION, "hud_style", DEFAULT_HUD_STYLE, SettingsOptions.HUD_STYLE_VALUES
	)
	show_route_band = ConfigReader.read_bool(
		cfg, SECTION, "show_route_band", DEFAULT_SHOW_ROUTE_BAND
	)
	show_speedometer = ConfigReader.read_bool(
		cfg, SECTION, "show_speedometer", DEFAULT_SHOW_SPEEDOMETER
	)
	speedometer_style = str(cfg.get_value(SECTION, "speedometer_style", DEFAULT_SPEEDOMETER_STYLE))
	reduce_flashing = ConfigReader.read_bool(
		cfg, SECTION, "reduce_flashing", DEFAULT_REDUCE_FLASHING
	)
	language = ConfigReader.read_string(
		cfg, SECTION, "language", DEFAULT_LANGUAGE, SettingsOptions.LANGUAGES
	)
	brightness = ConfigReader.read_float(cfg, SECTION, "brightness", DEFAULT_BRIGHTNESS)
	contrast = ConfigReader.read_float(cfg, SECTION, "contrast", DEFAULT_CONTRAST)
	saturation = ConfigReader.read_float(cfg, SECTION, "saturation", DEFAULT_SATURATION)


## Resets all values to default.
func reset() -> void:
	window_mode = DEFAULT_WINDOW_MODE
	screen = DEFAULT_SCREEN
	resolution = DEFAULT_RESOLUTION
	vsync = DEFAULT_VSYNC
	max_fps = DEFAULT_MAX_FPS
	show_fps = DEFAULT_SHOW_FPS
	hud_style = DEFAULT_HUD_STYLE
	show_route_band = DEFAULT_SHOW_ROUTE_BAND
	show_speedometer = DEFAULT_SHOW_SPEEDOMETER
	speedometer_style = DEFAULT_SPEEDOMETER_STYLE
	reduce_flashing = DEFAULT_REDUCE_FLASHING
	language = DEFAULT_LANGUAGE
	brightness = DEFAULT_BRIGHTNESS
	contrast = DEFAULT_CONTRAST
	saturation = DEFAULT_SATURATION


## Returns an independent copy.
func duplicate_settings() -> DisplaySettings:
	var copy := DisplaySettings.new()
	copy.window_mode = window_mode
	copy.screen = screen
	copy.resolution = resolution
	copy.vsync = vsync
	copy.max_fps = max_fps
	copy.show_fps = show_fps
	copy.hud_style = hud_style
	copy.show_route_band = show_route_band
	copy.show_speedometer = show_speedometer
	copy.speedometer_style = speedometer_style
	copy.reduce_flashing = reduce_flashing
	copy.language = language
	copy.brightness = brightness
	copy.contrast = contrast
	copy.saturation = saturation
	return copy
