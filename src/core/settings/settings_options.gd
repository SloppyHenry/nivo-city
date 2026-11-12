class_name SettingsOptions
extends RefCounted
## Konstanten, Enums und deutsche Text-Labels für die Einstellungen.
##
## Reine Datenklasse: keine DisplayServer-, Engine- oder Node-Aufrufe.

enum WindowMode { WINDOWED, BORDERLESS, FULLSCREEN, EXCLUSIVE }
enum VSync { DISABLED, ENABLED, ADAPTIVE, MAILBOX }
enum Quality { LOW, MEDIUM, HIGH, ULTRA }
enum Shadows { OFF, LOW, HIGH }
enum ViewDistance { NEAR, MEDIUM, FAR }
enum Preset { LOW, MEDIUM, HIGH, ULTRA, CUSTOM }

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

## Gültige Werte der Enums, explizit aufgelistet für die Validierung.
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
const RENDER_HEIGHT_NAMES: PackedStringArray = [
	"Sehr grob",
	"Grob",
	"Standard",
	"Fein",
	"Sehr fein",
]


static func _label(labels: PackedStringArray, index: int) -> String:
	if index < 0 or index >= labels.size():
		return ""
	return labels[index]


## Deutsche Bezeichnung für den Fenstermodus.
static func window_mode_label(value: WindowMode) -> String:
	return _label(WINDOW_MODE_LABELS, value)


## Deutsche Bezeichnung für die VSync-Einstellung.
static func vsync_label(value: VSync) -> String:
	return _label(VSYNC_LABELS, value)


## Deutsche Bezeichnung der Lichtqualität inklusive Lichtanzahl, z. B. „Hoch (24)“.
static func quality_label(value: Quality) -> String:
	var label_name: String = _label(QUALITY_NAMES, value)
	var budget: int = int(LIGHT_BUDGET.get(value, 0))
	return "%s (%d)" % [label_name, budget]


## Deutsche Bezeichnung für die Schattenqualität.
static func shadows_label(value: Shadows) -> String:
	return _label(SHADOWS_LABELS, value)


## Deutsche Bezeichnung für die Sichtweite.
static func view_distance_label(value: ViewDistance) -> String:
	return _label(VIEW_DISTANCE_LABELS, value)


## Deutsche Bezeichnung für das Grafik-Preset.
static func preset_label(value: Preset) -> String:
	return _label(PRESET_LABELS, value)


## Deutsche Bezeichnung der internen Renderhöhe, z. B. „Standard (360p)“.
static func render_height_label(height: int) -> String:
	var index: int = RENDER_HEIGHTS.find(height)
	if index < 0:
		return "%d p" % height
	return "%s (%dp)" % [RENDER_HEIGHT_NAMES[index], height]


## Deutsche Bezeichnung des FPS-Limits.
## -1 ergibt „Monitor (…)“, 0 ergibt „Unbegrenzt“, sonst „… FPS“.
static func fps_limit_label(limit: int, monitor_hz: int) -> String:
	if limit == -1:
		return "Monitor (%d Hz)" % monitor_hz
	if limit == 0:
		return "Unbegrenzt"
	return "%d FPS" % limit


## Auflösungstext mit Multiplikationszeichen, z. B. „1920 × 1080“.
static func resolution_label(size: Vector2i) -> String:
	return "%d × %d" % [size.x, size.y]


## Alle Auflösungen, die auf den Bildschirm passen (x und y ≤ Bildschirmgröße).
## Ist keine passend, gibt die kleinste Auflösung zurück. Nie leer.
static func resolutions_for_screen(screen_size: Vector2i) -> Array[Vector2i]:
	var fits: Array[Vector2i] = []
	for resolution: Vector2i in RESOLUTIONS:
		if resolution.x <= screen_size.x and resolution.y <= screen_size.y:
			fits.append(resolution)
	if fits.is_empty():
		fits.append(RESOLUTIONS[0])
	return fits


## Interne Rendergröße bei gegebener Höhe und Fenstergröße.
## Die Breite wird gerundet und auf eine gerade Zahl gebracht.
## Ist die Fensterhöhe <= 0, wird das Verhältnis 16:9 angenommen.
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
