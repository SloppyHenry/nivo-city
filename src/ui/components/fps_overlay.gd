class_name FpsOverlay
extends Label
## FPS display in the top right; 4× per second, color by frame rate.
##
## Only visible when `display.show_fps` is enabled in the settings.

const INTERVAL: float = 0.25
const GOOD_FPS: int = 55
const OK_FPS: int = 30

var _elapsed: float = 0.0


## Sets theme, font size, settings signal and visibility.
func _ready() -> void:
	theme = UiTheme.build()
	var mono := UiFonts.mono_medium()
	if mono != null:
		add_theme_font_override("font", mono)
	add_theme_font_size_override("font_size", 8)
	add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	add_theme_constant_override("outline_size", 3)
	Settings.changed.connect(_on_settings_changed)
	_update_visibility()


## Reapplies visibility only when the display section changed.
func _on_settings_changed(section: StringName) -> void:
	if section == &"display":
		_update_visibility()


## Turns the display on or off and adjusts processing.
func _update_visibility() -> void:
	visible = Settings.data.display.show_fps
	set_process(visible)


## Reads the frame rate at the interval, sets text and color.
func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < INTERVAL:
		return
	_elapsed = 0.0
	var fps: int = roundi(Engine.get_frames_per_second())
	text = "%d FPS" % fps
	add_theme_color_override("font_color", color_for(fps))


## Color by frame rate: green from GOOD_FPS, yellow from OK_FPS, otherwise red.
static func color_for(fps: int) -> Color:
	if fps >= GOOD_FPS:
		return NeonPalette.SIGNAL_GREEN
	if fps >= OK_FPS:
		return NeonPalette.SIGNAL_YELLOW
	return NeonPalette.SIGNAL_RED
