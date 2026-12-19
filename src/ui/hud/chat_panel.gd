class_name ChatPanel
extends VBoxContainer
## In-game chat: the last lines in the bottom left, fading out after a while;
## T or D-pad up opens the input (on-screen keyboard with a gamepad).
## While the input is open it counts as a menu ([MouseCapture]): the figure stands still.

## Text to send; the game client sends it to the server.
signal submitted(text: String)

const ACTION := &"chat_open"
const MAX_LINES := 8
const SHOW_SECONDS := 12.0
const FADE_SECONDS := 2.0
const WIDTH := 260.0
const MARGIN := 10.0

var _lines := VBoxContainer.new()
var _edit := LineEdit.new()
## Line ID → Label.
var _by_id: Dictionary[int, Label] = {}
var _since: float = SHOW_SECONDS + FADE_SECONDS


func _init() -> void:
	name = "ChatPanel"
	theme = UiTheme.build()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = MARGIN
	offset_right = MARGIN + WIDTH
	# Above the minimap in the bottom left.
	offset_bottom = -Minimap.TOP_FROM_BOTTOM - MARGIN
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lines)
	_edit.max_length = ChatMessage.MAX_TEXT
	_edit.placeholder_text = "Nachricht … (Enter senden, Esc schließen)"
	_edit.visible = false
	_edit.add_to_group(MouseCapture.OVERLAY_GROUP)
	_edit.text_submitted.connect(_on_submit)
	add_child(_edit)
	PadKeyboard.attach(_edit)


## New line; empty [param name] = message from the server.
func add_line(id: int, name_text: String, text: String) -> void:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text if name_text.is_empty() else "%s: %s" % [name_text, text]
	var color := NeonPalette.NEON_YELLOW if name_text.is_empty() else NeonPalette.UI_TEXT
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	label.add_theme_constant_override("outline_size", 4)
	_lines.add_child(label)
	_by_id[id] = label
	while _lines.get_child_count() > MAX_LINES:
		_drop(_lines.get_child(0) as Label)
	_since = 0.0


## Removes line [param id] (deleted by the admin service).
func remove_line(id: int) -> void:
	if _by_id.has(id):
		_drop(_by_id[id])


func is_typing() -> bool:
	return _edit.visible


func open() -> void:
	_edit.visible = true
	_edit.text = ""
	_edit.grab_focus()
	_since = 0.0


func close() -> void:
	_edit.visible = false
	_edit.release_focus()


func _drop(label: Label) -> void:
	for id: int in _by_id.keys():
		if _by_id[id] == label:
			_by_id.erase(id)
	_lines.remove_child(label)
	label.queue_free()


func _on_submit(text: String) -> void:
	var clean := ChatMessage.clean(text)
	close()
	if not clean.is_empty():
		submitted.emit(clean)


func _unhandled_input(event: InputEvent) -> void:
	if not is_typing() and event.is_action_pressed(ACTION) and not MouseCapture.blocked(get_tree()):
		open()
		get_viewport().set_input_as_handled()
	elif is_typing() and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_since += delta if not is_typing() else 0.0
	var fade := clampf((_since - SHOW_SECONDS) / FADE_SECONDS, 0.0, 1.0)
	_lines.modulate.a = 1.0 - fade
