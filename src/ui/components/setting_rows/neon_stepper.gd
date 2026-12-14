class_name NeonStepper
extends Button
## Value box "‹ Hoch ›": left/right (keys, pad, or a click on the left or right
## half) steps through the entries. Stops at both ends.

signal item_selected(index: int)

var _items: PackedStringArray = PackedStringArray()
var _selected := -1
var _left: NeonMenuIcon
var _right: NeonMenuIcon


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(112.0, 14.0)
	clip_text = true
	add_theme_stylebox_override("normal", NeonMenuStyle.stepper_box(false))
	add_theme_stylebox_override("hover", NeonMenuStyle.stepper_box(true))
	add_theme_stylebox_override("pressed", NeonMenuStyle.stepper_box(true))
	add_theme_stylebox_override("focus", NeonMenuStyle.stepper_box(true))
	add_theme_stylebox_override("disabled", NeonMenuStyle.stepper_box(false))
	add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	for key: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		add_theme_color_override(key, NeonPalette.UI_TEXT)
	_left = _chevron(&"chevron_l", 0.0)
	_right = _chevron(&"chevron_r", 1.0)


func _chevron(id: StringName, side: float) -> NeonMenuIcon:
	var ic := NeonMenuIcon.new(id, NeonPalette.UI_TEXT, 8.0, 1.0)
	ic.anchor_left = side
	ic.anchor_right = side
	ic.anchor_top = 0.5
	ic.anchor_bottom = 0.5
	ic.offset_left = 3.0 if side == 0.0 else -11.0
	ic.offset_right = ic.offset_left + 8.0
	ic.offset_top = -4.0
	ic.offset_bottom = 4.0
	add_child(ic)
	return ic


func clear() -> void:
	_items = PackedStringArray()
	_selected = -1
	_refresh()


func add_item(label: String) -> void:
	_items.append(label)
	_refresh()


## Selects without a signal (like OptionButton.select).
func select(index: int) -> void:
	_selected = clampi(index, -1, _items.size() - 1)
	_refresh()


func get_selected_index() -> int:
	return _selected


func _refresh() -> void:
	text = _items[_selected] if _selected >= 0 and _selected < _items.size() else "–"
	_left.tint = Color(NeonPalette.UI_TEXT, 1.0 if _selected > 0 else 0.3)
	_right.tint = Color(NeonPalette.UI_TEXT, 1.0 if _selected < _items.size() - 1 else 0.3)
	_left.queue_redraw()
	_right.queue_redraw()


func step(direction: int) -> void:
	if disabled or _items.is_empty():
		return
	var next := clampi(_selected + direction, 0, _items.size() - 1)
	if next == _selected:
		return
	_selected = next
	_refresh()
	item_selected.emit(_selected)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left", true):
		step(-1)
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		step(1)
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		step(1 if _selected < _items.size() - 1 else -_items.size())
		accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			grab_focus()
			step(-1 if mb.position.x < size.x * 0.5 else 1)
			accept_event()
