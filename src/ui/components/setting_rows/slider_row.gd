class_name SliderRow
extends HBoxContainer
## Settings row with a label, range slider and value display.
##
## The formatter (Callable) shapes the display, e.g. "80 %" or "1.25".
## Values are set without a signal so no feedback loop arises.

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
	_label.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	_value.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	var mono := UiFonts.mono()
	if mono != null:
		_value.add_theme_font_override("font", mono)


## Sets the label and remembers the tooltip for row, label and control.
func setup(label_text: String, tooltip: String = "") -> void:
	_label.text = label_text
	_tooltip = tooltip
	tooltip_text = tooltip
	_label.tooltip_text = tooltip
	_slider.tooltip_text = tooltip
	_value.tooltip_text = tooltip


## Locks or unlocks the slider; shows the reason text while locked.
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


## Returns the control so the menu can set the focus.
func focus_control() -> Control:
	return _slider


## Sets range, step and initial value; fills value and text without a signal.
func set_range(
	min_value: float, max_value: float, step: float, value: float, formatter: Callable
) -> void:
	_formatter = formatter
	# When the limits change, the slider clamps and would otherwise emit a value.
	_silent = true
	_slider.min_value = min_value
	_slider.max_value = max_value
	_slider.step = step
	_slider.set_value_no_signal(value)
	_silent = false
	_update_text(value)


## Sets the value without a signal and updates the display.
func set_value_silently(value: float) -> void:
	_slider.set_value_no_signal(value)
	_update_text(value)


## Formats a percentage (0..1) as "80 %".
static func format_percent(value: float) -> String:
	return "%d %%" % roundi(value * 100.0)


## Decimal number with two places as text.
static func format_decimal(value: float) -> String:
	return "%.2f" % value


## Integer as text.
static func format_int(value: float) -> String:
	return str(roundi(value))


## Fills the display with the formatter or the default format.
func _update_text(value: float) -> void:
	if _formatter.is_valid():
		_value.text = String(_formatter.call(value))
		return
	_value.text = "%.2f" % value


## Slider value: updates the display and forwards it.
func _on_slider_changed(value: float) -> void:
	if _silent:
		return
	_update_text(value)
	value_changed.emit(value)
