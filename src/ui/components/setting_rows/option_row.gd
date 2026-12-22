class_name OptionRow
extends HBoxContainer
## Settings row with a label and a stepper "‹ value ›" ([NeonStepper]), or a
## row of segment buttons for few entries ([method set_segmented]).
##
## Values are always set without a signal so the menu doesn't cause a feedback
## loop. The index goes from left to right into the settings tabs.

signal value_changed(index: int)

var _tooltip: String = ""
## Number of leading entries shown as segments; 0 = stepper.
var _segments := 0
var _segment_box: HBoxContainer = null

@onready var _label: Label = %Label
var _option := NeonStepper.new()


## Builds the stepper and connects its selection signal.
func _ready() -> void:
	_label.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	add_child(_option)
	_option.item_selected.connect(_on_item_selected)


## Shows the first [param count] entries as buttons instead of the stepper.
func set_segmented(count: int) -> void:
	_segments = count
	_option.visible = false
	_segment_box = HBoxContainer.new()
	_segment_box.add_theme_constant_override("separation", 2)
	add_child(_segment_box)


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
	if _segment_box != null and _segment_box.get_child_count() > 0:
		var i := clampi(_option.get_selected_index(), 0, _segment_box.get_child_count() - 1)
		return _segment_box.get_child(i) as Control
	return _option


## Builds the options and sets the selected index without a signal.
func set_items(labels: PackedStringArray, selected: int) -> void:
	_option.clear()
	for label: String in labels:
		_option.add_item(label)
	if selected >= 0 and selected < labels.size():
		_option.select(selected)
	_build_segments(labels)


func _build_segments(labels: PackedStringArray) -> void:
	if _segment_box == null:
		return
	if _segment_box.get_child_count() == mini(_segments, labels.size()):
		_mark_segments()  # same buttons: rebuilding would drop the keyboard focus
		return
	for c: Node in _segment_box.get_children():
		_segment_box.remove_child(c)
		c.queue_free()
	for i: int in mini(_segments, labels.size()):
		var b := Button.new()
		b.text = labels[i]
		b.custom_minimum_size = Vector2(32.0, 14.0)
		b.pressed.connect(_on_item_selected.bind(i))
		_segment_box.add_child(b)
	_mark_segments()


## Lights up the selected segment.
func _mark_segments() -> void:
	if _segment_box == null:
		return
	for i: int in _segment_box.get_child_count():
		var b := _segment_box.get_child(i) as Button
		NeonMenuStyle.style_button(b, i == _option.get_selected_index())
		b.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)


## Changes the selection without a signal (OptionButton.select emits no signal).
func set_selected(index: int) -> void:
	_option.select(index)
	_mark_segments()


## Currently selected index, read without a signal.
func get_selected() -> int:
	return _option.get_selected_index()


## The user's selection: forwards the index.
func _on_item_selected(index: int) -> void:
	_option.select(index)
	_mark_segments()
	value_changed.emit(index)
