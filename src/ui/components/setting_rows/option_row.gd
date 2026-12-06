class_name OptionRow
extends HBoxContainer
## Settings row with a label and a selection field (OptionButton).
##
## Values are always set without a signal so the menu doesn't cause a feedback
## loop. The index goes from left to right into the settings tabs.

signal value_changed(index: int)

var _tooltip: String = ""

@onready var _label: Label = %Label
@onready var _option: OptionButton = %Option


## Connects the OptionButton's selection signal.
func _ready() -> void:
	_option.item_selected.connect(_on_item_selected)


## Sets the label and remembers the tooltip for row, label and control.
func setup(label_text: String, tooltip: String = "") -> void:
	_label.text = label_text
	_tooltip = tooltip
	tooltip_text = tooltip
	_label.tooltip_text = tooltip
	_option.tooltip_text = tooltip


## Locks or unlocks the control; shows the reason text while locked.
func set_disabled(value: bool, reason: String) -> void:
	_option.disabled = value
	if value:
		tooltip_text = reason
		_label.tooltip_text = reason
		_option.tooltip_text = reason
		_label.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
		return
	_label.remove_theme_color_override("font_color")
	tooltip_text = _tooltip
	_label.tooltip_text = _tooltip
	_option.tooltip_text = _tooltip


## Returns the control so the menu can set the focus.
func focus_control() -> Control:
	return _option


## Builds the options and sets the selected index without a signal.
func set_items(labels: PackedStringArray, selected: int) -> void:
	_option.clear()
	for label: String in labels:
		_option.add_item(label)
	if selected >= 0 and selected < labels.size():
		_option.select(selected)


## Changes the selection without a signal (OptionButton.select emits no signal).
func set_selected(index: int) -> void:
	_option.select(index)


## Currently selected index, read without a signal.
func get_selected() -> int:
	return _option.get_selected_index()


## The user's selection: forwards the index.
func _on_item_selected(index: int) -> void:
	value_changed.emit(index)
