class_name PadKeyboard
extends Control
## On-screen keyboard for the gamepad. A types, X deletes, Y adds a space,
## Start accepts, B cancels. Characters the field doesn't allow are disabled.
## Where the system offers its own keyboard, that one opens instead.

const ROWS: PackedStringArray = ["1234567890", "qwertzuiopü", "asdfghjklöä", "yxcvbnmß-_."]
const EXTRA: Array[String] = ["Groß/klein", "Leer", "Löschen", "Fertig"]
const HINT := "A tippen · X löschen · Y Leerzeichen · Start fertig · B abbrechen"
## These gamepad buttons go to the keys themselves (A and D-pad).
const _PASS: Array[JoyButton] = [
	JOY_BUTTON_A,
	JOY_BUTTON_DPAD_UP,
	JOY_BUTTON_DPAD_DOWN,
	JOY_BUTTON_DPAD_LEFT,
	JOY_BUTTON_DPAD_RIGHT,
]

var text := ""
## Key rows, top to bottom.
var keys: Array = []

var _edit: LineEdit
var _allowed := ""
var _upper := false
var _preview := Label.new()


## Makes [param edit] usable with a gamepad: A opens the keyboard, ↑/↓ (and with the
## gamepad ←/→) leave the field. [param allowed]: allowed characters, "" = all.
static func attach(edit: LineEdit, allowed: String = "") -> void:
	edit.gui_input.connect(_on_field_input.bind(edit, allowed))


static func _on_field_input(event: InputEvent, edit: LineEdit, allowed: String) -> void:
	var button := event as InputEventJoypadButton
	if button != null and PadBinds.logical(button.button_index) == JOY_BUTTON_A:
		edit.accept_event()
		if button.pressed and edit.editable:
			_open(edit, allowed)
		return
	var sides := {"ui_up": SIDE_TOP, "ui_down": SIDE_BOTTOM}
	if button != null or event is InputEventJoypadMotion:
		sides.merge({"ui_left": SIDE_LEFT, "ui_right": SIDE_RIGHT})
	for action: String in sides:
		if event.is_action_pressed(action):
			var next := edit.find_valid_focus_neighbor(sides[action])
			if next != null:
				edit.accept_event()
				next.grab_focus()
			return


static func _open(edit: LineEdit, allowed: String) -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		edit.edit()
		DisplayServer.virtual_keyboard_show(edit.text, edit.get_global_rect())
		return
	var host := edit as Control
	while host.get_parent() is Control:
		host = host.get_parent() as Control
	host.add_child(PadKeyboard.new(edit, allowed))


func _init(edit: LineEdit = null, allowed: String = "") -> void:
	name = "PadKeyboard"
	_edit = edit
	_allowed = allowed
	if edit != null:
		text = edit.text
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	theme = UiTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(NeonPalette.NIGHT_SKY, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	panel.add_child(col)
	_preview.add_theme_font_override("font", UiFonts.mono_medium())
	_preview.add_theme_font_size_override("font_size", UiFonts.SIZE + 4)
	col.add_child(_preview)
	for row: String in ROWS:
		_add_row(col, row.split(""), 24.0)
	_add_row(col, PackedStringArray(EXTRA), 64.0)
	var hint := Label.new()
	hint.text = HINT
	hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	col.add_child(hint)
	_link_keys()
	_show_text()
	(keys[1][0] as Button).grab_focus()


## Presses key [param label] (character or entry from [constant EXTRA]).
func press(label: String) -> void:
	match label:
		"Groß/klein":
			_upper = not _upper
			_relabel()
		"Leer":
			_type(" ")
		"Löschen":
			text = text.left(-1)
			_show_text()
		"Fertig":
			close(true)
		_:
			_type(label.to_upper() if _upper and label != "ß" else label)


## Closes; with [param keep] the text goes into the field.
func close(keep: bool) -> void:
	if keep:
		_edit.text = text
		_edit.caret_column = text.length()
		_edit.text_changed.emit(text)
	_edit.grab_focus()
	get_parent().remove_child(self)
	queue_free()


func _type(ch: String) -> void:
	if _edit.max_length > 0 and text.length() >= _edit.max_length:
		return
	if _fits(ch):
		text += ch
		_show_text()


func _fits(ch: String) -> bool:
	return _allowed.is_empty() or _allowed.contains(ch.to_lower())


func _show_text() -> void:
	_preview.text = text + "_"


func _add_row(col: Control, labels: PackedStringArray, width: float) -> void:
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 3)
	col.add_child(line)
	var row: Array[Button] = []
	for label: String in labels:
		var b := Button.new()
		b.text = label
		b.custom_minimum_size = Vector2(width, 20.0)
		b.disabled = label.length() == 1 and not _fits(label)
		b.pressed.connect(func() -> void: press(b.text))
		line.add_child(b)
		row.append(b)
	keys.append(row)


## Fixed focus neighbors with wraparound so the focus doesn't leave the keyboard.
func _link_keys() -> void:
	for y: int in keys.size():
		var row: Array[Button] = keys[y]
		for x: int in row.size():
			var b := row[x]
			b.focus_neighbor_left = b.get_path_to(row[posmod(x - 1, row.size())])
			b.focus_neighbor_right = b.get_path_to(row[(x + 1) % row.size()])
			b.focus_neighbor_top = b.get_path_to(_under(posmod(y - 1, keys.size()), x, row.size()))
			b.focus_neighbor_bottom = b.get_path_to(_under((y + 1) % keys.size(), x, row.size()))
			b.focus_next = b.focus_neighbor_right
			b.focus_previous = b.focus_neighbor_left


## Key of row [param y] below or above column [param x] of [param count].
func _under(y: int, x: int, count: int) -> Button:
	var row: Array[Button] = keys[y]
	return row[int((x + 0.5) * row.size() / count)]


func _relabel() -> void:
	for i: int in ROWS.size():
		for b: Button in keys[i]:
			if b.text != "ß":
				b.text = b.text.to_upper() if _upper else b.text.to_lower()


## B, X, Y and Start belong to the keyboard; the shoulder buttons stay here too.
func _input(event: InputEvent) -> void:
	var view := get_viewport()
	var button := event as InputEventJoypadButton
	if event.is_action_pressed("ui_cancel"):
		close(false)
	elif button != null and PadBinds.logical(button.button_index) not in _PASS:
		if button.pressed:
			_on_button(PadBinds.logical(button.button_index) as JoyButton)
	else:
		return
	view.set_input_as_handled()


func _on_button(index: JoyButton) -> void:
	if index == JOY_BUTTON_X:
		press("Löschen")
	elif index == JOY_BUTTON_Y:
		press("Leer")
	elif index == JOY_BUTTON_START:
		close(true)
