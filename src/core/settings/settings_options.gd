class_name SettingsOptions
extends RefCounted
## Constants, enums and German text labels for the settings.
##
## Pure data class: no DisplayServer, engine or node calls.

enum WindowMode { WINDOWED, BORDERLESS, FULLSCREEN, EXCLUSIVE }
enum VSync { DISABLED, ENABLED, ADAPTIVE, MAILBOX }
enum Quality { LOW, MEDIUM, HIGH, ULTRA }
enum Shadows { OFF, LOW, HIGH }
enum ViewDistance { NEAR, MEDIUM, FAR }
enum Preset { LOW, MEDIUM, HIGH, ULTRA, CUSTOM }
enum HudStyle { NEON, GEDAEMPFT, SCHLICHT }
enum FigureStyle { VOXEL, SMOOTH }

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160),
]
const RENDER_HEIGHTS: Array[int] = [180, 270, 360, 540, 720]
const FPS_LIMITS: Array[int] = [-1, 30, 60, 90, 120, 144, 165, 240, 0]
const LIGHT_BUDGET: Dictionary = {
	Quality.LOW: 8,
	Quality.MEDIUM: 16,
	Quality.HIGH: 24,
	Quality.ULTRA: 40,
}

## Valid enum values, listed explicitly for validation.
const WINDOW_MODE_VALUES: Array[int] = [
	WindowMode.WINDOWED,
	WindowMode.BORDERLESS,
	WindowMode.FULLSCREEN,
	WindowMode.EXCLUSIVE,
]
const VSYNC_VALUES: Array[int] = [
	VSync.DISABLED,
	VSync.ENABLED,
	VSync.ADAPTIVE,
	VSync.MAILBOX,
]
const QUALITY_VALUES: Array[int] = [Quality.LOW, Quality.MEDIUM, Quality.HIGH, Quality.ULTRA]
const SHADOWS_VALUES: Array[int] = [Shadows.OFF, Shadows.LOW, Shadows.HIGH]
const VIEW_DISTANCE_VALUES: Array[int] = [ViewDistance.NEAR, ViewDistance.MEDIUM, ViewDistance.FAR]
const PRESET_VALUES: Array[int] = [
	Preset.LOW, Preset.MEDIUM, Preset.HIGH, Preset.ULTRA, Preset.CUSTOM
]
const FIGURE_STYLE_VALUES: Array[int] = [FigureStyle.VOXEL, FigureStyle.SMOOTH]

const HUD_STYLE_VALUES: Array[int] = [HudStyle.NEON, HudStyle.GEDAEMPFT, HudStyle.SCHLICHT]

const WINDOW_MODE_LABELS: PackedStringArray = [
	"Fenster",
	"Rahmenloses Fenster",
	"Vollbild",
	"Exklusives Vollbild",
]
const VSYNC_LABELS: PackedStringArray = ["Aus", "An", "Adaptiv", "Mailbox"]
const QUALITY_NAMES: PackedStringArray = ["Niedrig", "Mittel", "Hoch", "Ultra"]
const SHADOWS_LABELS: PackedStringArray = ["Aus", "Niedrig", "Hoch"]
const VIEW_DISTANCE_LABELS: PackedStringArray = ["Nah", "Mittel", "Weit"]
const PRESET_LABELS: PackedStringArray = [
	"Niedrig",
	"Mittel",
	"Hoch",
	"Ultra",
	"Benutzerdefiniert",
]
const HUD_STYLE_LABELS: PackedStringArray = ["Neon", "Gedämpft", "Schlicht"]
const RENDER_HEIGHT_NAMES: PackedStringArray = [
	"Sehr grob",
	"Grob",
	"Standard",
	"Fein",
	"Sehr fein",
]
const FIGURE_STYLE_LABELS: PackedStringArray = [
	"Pixel-Figuren (Voxel)",
	"3D-Figuren",
]
const LANGUAGES: PackedStringArray = ["de", "en"]
const LANGUAGE_LABELS: PackedStringArray = ["Deutsch", "English"]
const DEFAULT_LANGUAGE: String = "de"


static func _label(labels: PackedStringArray, index: int) -> String:
	if index < 0 or index >= labels.size():
		return ""
	return labels[index]


## German label for the window mode.
static func window_mode_label(value: WindowMode) -> String:
	return _label(WINDOW_MODE_LABELS, value)


## German label for the VSync setting.
static func vsync_label(value: VSync) -> String:
	return _label(VSYNC_LABELS, value)


## German label of the light quality including the light count, e.g. "Hoch (24)".
static func quality_label(value: Quality) -> String:
	var label_name: String = _label(QUALITY_NAMES, value)
	var budget: int = int(LIGHT_BUDGET.get(value, 0))
	return "%s (%d)" % [label_name, budget]


## German label for the shadow quality.
static func shadows_label(value: Shadows) -> String:
	return _label(SHADOWS_LABELS, value)


## German label for the view distance.
static func view_distance_label(value: ViewDistance) -> String:
	return _label(VIEW_DISTANCE_LABELS, value)


## German label for the HUD style.
static func hud_style_label(value: HudStyle) -> String:
	return _label(HUD_STYLE_LABELS, value)


## German label for the graphics preset.
static func preset_label(value: Preset) -> String:
	return _label(PRESET_LABELS, value)


## German label for the character figure style.
static func figure_style_label(value: FigureStyle) -> String:
	return _label(FIGURE_STYLE_LABELS, value)


## Display label for a language code (e.g. "de" -> "Deutsch").
static func language_label(code: String) -> String:
	return _label(LANGUAGE_LABELS, LANGUAGES.find(code))


## German label of the internal render height, e.g. "Standard (360p)".
static func render_height_label(height: int) -> String:
	var index: int = RENDER_HEIGHTS.find(height)
	if index < 0:
		return "%d p" % height
	return "%s (%dp)" % [RENDER_HEIGHT_NAMES[index], height]


## German label of the FPS limit.
## -1 gives "Monitor (…)", 0 gives "Unbegrenzt", otherwise "… FPS".
static func fps_limit_label(limit: int, monitor_hz: int) -> String:
	if limit == -1:
		return "Monitor (%d Hz)" % monitor_hz
	if limit == 0:
		return "Unbegrenzt"
	return "%d FPS" % limit


## Resolution text with a multiplication sign, e.g. "1920 × 1080".
static func resolution_label(size: Vector2i) -> String:
	return "%d × %d" % [size.x, size.y]


## All resolutions that fit on the screen (x and y ≤ screen size).
## If none fits, returns the smallest resolution. Never empty.
static func resolutions_for_screen(screen_size: Vector2i) -> Array[Vector2i]:
	var fits: Array[Vector2i] = []
	for resolution: Vector2i in RESOLUTIONS:
		if resolution.x <= screen_size.x and resolution.y <= screen_size.y:
			fits.append(resolution)
	if fits.is_empty():
		fits.append(RESOLUTIONS[0])
	return fits


## Internal render size for the given height and window size.
## The width is rounded and made even.
## If the window height is <= 0, a 16:9 ratio is assumed.
static func render_size(render_height: int, window_size: Vector2i) -> Vector2i:
	var width: int = 16
	var height: int = 9
	if window_size.y > 0:
		width = window_size.x
		height = window_size.y
	var ratio_width: int = roundi(float(render_height) * float(width) / float(height))
	if ratio_width % 2 == 1:
		ratio_width += 1
	return Vector2i(ratio_width, render_height)
