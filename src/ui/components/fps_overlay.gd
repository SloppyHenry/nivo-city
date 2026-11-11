class_name FpsOverlay
extends Label
## FPS-Anzeige oben rechts; 4× pro Sekunde, Farbe nach Bildrate.
##
## Sichtbar nur, wenn `display.show_fps` in den Einstellungen aktiv ist.

const INTERVAL: float = 0.25
const GOOD_FPS: int = 55
const OK_FPS: int = 30

var _elapsed: float = 0.0


## Theme, Schriftgröße, Settings-Signal und Sichtbarkeit setzen.
func _ready() -> void:
	theme = NeonThemeBuilder.build()
	add_theme_font_size_override("font_size", 8)
	Settings.changed.connect(_on_settings_changed)
	_update_visibility()


## Sichtbarkeit nur bei geänderter Display-Sektion neu anwenden.
func _on_settings_changed(section: StringName) -> void:
	if section == &"display":
		_update_visibility()


## Anzeige ein- oder ausschalten und die Prozessaktivierung anpassen.
func _update_visibility() -> void:
	visible = Settings.data.display.show_fps
	set_process(visible)


## Bildrate im Intervall ablesen, Text und Farbe setzen.
func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < INTERVAL:
		return
	_elapsed = 0.0
	var fps: int = roundi(Engine.get_frames_per_second())
	text = "%d FPS" % fps
	add_theme_color_override("font_color", color_for(fps))


## Farbe nach Bildrate: grün ab GOOD_FPS, gelb ab OK_FPS, sonst rot.
static func color_for(fps: int) -> Color:
	if fps >= GOOD_FPS:
		return NeonPalette.SIGNAL_GREEN
	if fps >= OK_FPS:
		return NeonPalette.SIGNAL_YELLOW
	return NeonPalette.SIGNAL_RED
