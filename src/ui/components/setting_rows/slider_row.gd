class_name SliderRow
extends HBoxContainer
## Einstellungszeile mit Beschriftung, Range-Slider und Wertanzeige.
##
## Der Formatter (Callable) formt die Anzeige, z. B. "80 %" oder "1.25".
## Werte werden ohne Signal gesetzt, damit keine Rückkopplung entsteht.

signal value_changed(value: float)

var _tooltip: String = ""
var _formatter: Callable = Callable()
var _silent: bool = false

@onready var _label: Label = %Label
@onready var _slider: HSlider = %Slider
@onready var _value: Label = %Value


## Slider-Signal verbinden.
func _ready() -> void:
	_slider.value_changed.connect(_on_slider_changed)


## Beschriftung setzen und den Tooltip für Zeile, Label und Steuerelement merken.
func setup(label_text: String, tooltip: String = "") -> void:
	_label.text = label_text
	_tooltip = tooltip
	tooltip_text = tooltip
	_label.tooltip_text = tooltip
	_slider.tooltip_text = tooltip
	_value.tooltip_text = tooltip


## Slider sperren oder freigeben; im gesperrten Zustand den Grundtext zeigen.
func set_disabled(value: bool, reason: String) -> void:
	_slider.editable = not value
	if value:
		tooltip_text = reason
		_label.tooltip_text = reason
		_slider.tooltip_text = reason
		_label.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
		return
	_label.remove_theme_color_override("font_color")
	tooltip_text = _tooltip
	_label.tooltip_text = _tooltip
	_slider.tooltip_text = _tooltip


## Steuerelement zurückgeben, damit das Menü den Fokus setzen kann.
func focus_control() -> Control:
	return _slider


## Bereich, Schrittweite und Anfangswert setzen; Wert und Text ohne Signal füllen.
func set_range(
	min_value: float,
	max_value: float,
	step: float,
	value: float,
	formatter: Callable
) -> void:
	_formatter = formatter
	# Beim Ändern der Grenzen klemmt der Slider und meldet sonst einen Wert.
	_silent = true
	_slider.min_value = min_value
	_slider.max_value = max_value
	_slider.step = step
	_slider.set_value_no_signal(value)
	_silent = false
	_update_text(value)


## Wert ohne Signal setzen und die Anzeige aktualisieren.
func set_value_silently(value: float) -> void:
	_slider.set_value_no_signal(value)
	_update_text(value)


## Prozentwert (0..1) als "80 %" formatieren.
static func format_percent(value: float) -> String:
	return "%d %%" % roundi(value * 100.0)


## Dezimalzahl mit zwei Stellen als Text.
static func format_decimal(value: float) -> String:
	return "%.2f" % value


## Ganzzahl als Text.
static func format_int(value: float) -> String:
	return str(roundi(value))


## Anzeige mit Formatter oder Standardformat füllen.
func _update_text(value: float) -> void:
	if _formatter.is_valid():
		_value.text = String(_formatter.call(value))
		return
	_value.text = "%.2f" % value


## Wert des Sliders: Anzeige aktualisieren und weitermelden.
func _on_slider_changed(value: float) -> void:
	if _silent:
		return
	_update_text(value)
	value_changed.emit(value)
