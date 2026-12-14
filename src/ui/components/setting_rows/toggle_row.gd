class_name ToggleRow
extends HBoxContainer
## Settings row with a label and an on/off button (CheckButton).
##
## The state is set without a signal so the menu doesn't cause a feedback
## loop; the button is drawn as a neon switch ([NeonSwitch]).

signal toggled(value: bool)

var _tooltip: String = ""

@onready var _label: Label = %Label
@onready var _toggle: CheckButton = %Toggle


## Connects the CheckButton's signal and sets the initial text.
func _ready() -> void:
	_toggle.toggled.connect(_on_toggled)
	_toggle.text = ""
	_label.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	NeonSwitch.dress(_toggle)


## Sets the label and remembers the tooltip for row, label and control.
func setup(label_text: String, tooltip: String = "") -> void:
	_label.text = label_text
	_tooltip = tooltip
	tooltip_text = tooltip
	_label.tooltip_text = tooltip
	_toggle.tooltip_text = tooltip


## Locks or unlocks the button; shows the reason text while locked.
func set_disabled(value: bool, reason: String) -> void:
	_toggle.disabled = value
	if value:
		tooltip_text = reason
		_label.tooltip_text = reason
		_toggle.tooltip_text = reason
		_label.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
		return
	_label.remove_theme_color_override("font_color")
	tooltip_text = _tooltip
	_label.tooltip_text = _tooltip
	_toggle.tooltip_text = _tooltip


## Returns the control so the menu can set the focus.
func focus_control() -> Control:
	return _toggle


## Sets the state without a signal (set_pressed_no_signal emits no signal).
func set_pressed_silently(value: bool) -> void:
	_toggle.set_pressed_no_signal(value)
	_update_text(value)


## Adjusts the button text to the state.
func _update_text(_value: bool) -> void:
	_toggle.queue_redraw()


## Button click: adjusts the text and forwards it.
func _on_toggled(value: bool) -> void:
	_update_text(value)
	toggled.emit(value)
