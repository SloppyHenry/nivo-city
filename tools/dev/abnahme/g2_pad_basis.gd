extends "res://tools/dev/ui/ui_e2e.gd"
## Gamepad-Eingaben und Fokus-Wege für `g2_pad.gd`.

const SIDES := {
	JOY_BUTTON_DPAD_UP: SIDE_TOP,
	JOY_BUTTON_DPAD_DOWN: SIDE_BOTTOM,
	JOY_BUTTON_DPAD_LEFT: SIDE_LEFT,
	JOY_BUTTON_DPAD_RIGHT: SIDE_RIGHT,
}


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _pad(button: JoyButton, times: int = 1) -> void:
	for i: int in times:
		for down: bool in [true, false]:
			var e := InputEventJoypadButton.new()
			e.button_index = button
			e.pressed = down
			_send(e)
			await process_frame
		await _frames(3)


func _hold(button: JoyButton, frames: int) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		_send(e)
		await _frames(frames if down else 3)


func _axis(axis: JoyAxis, value: float, frames: int) -> void:
	for v: float in [value, 0.0]:
		var e := InputEventJoypadMotion.new()
		e.axis = axis
		e.axis_value = v
		_send(e)
		await _frames(frames if v != 0.0 else 3)


func _focus() -> Control:
	return root.gui_get_focus_owner()


## Alle per Steuerkreuz vom Fokus aus erreichbaren Elemente mit dem Tastenweg dorthin.
## Jedes wird kurz fokussiert, damit Rollbereiche wie beim echten Gehen mitlaufen.
func _paths() -> Dictionary:
	var start := _focus()
	var out := {start: []}
	var queue: Array[Control] = [start]
	while not queue.is_empty():
		var at: Control = queue.pop_front()
		at.grab_focus()
		await process_frame
		await process_frame
		for button: JoyButton in SIDES:
			if at is Range and button in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
				continue
			var next := at.find_valid_focus_neighbor(SIDES[button])
			if next != null and not out.has(next):
				out[next] = (out[at] as Array) + [button]
				queue.append(next)
	start.grab_focus()
	await _frames(3)
	return out


## Mit dem Steuerkreuz zu [param target] gehen.
func _go(target: Control) -> bool:
	if target == null or _focus() == null:
		return false
	var paths: Dictionary = await _paths()
	if not paths.has(target):
		return false
	for button: JoyButton in paths[target]:
		await _pad(button)
	return _focus() == target


func _press(text: String) -> bool:
	if not await _go(_button(text)):
		print("UI nicht erreichbar: ", text, " Fokus ", _focus())
		return false
	await _pad(JOY_BUTTON_A)
	return true


## Sichtbare, bedienbare Elemente unter [param node], die das Steuerkreuz nicht erreicht.
func _unreachable(node: Node) -> Array[String]:
	var paths: Dictionary = await _paths()
	var out: Array[String] = []
	for c: Control in node.find_children("*", "Control", true, false):
		var b := c as BaseButton
		var usable: bool = c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree()
		if usable and not (b != null and b.disabled) and not c is ScrollBar and not paths.has(c):
			out.append(str(c.get("text")) if c.get("text") != null else str(c.name))
	return out


## Hinweistexte zeigen die Gamepad-Belegung und nennen keine Tasten. Vorher ein folgenloser
## Gamepad-Druck, damit eine echte Maus am Rechner das Ergebnis nicht verfälscht.
func _hint_is_pad(node: Node) -> bool:
	await _pad(JOY_BUTTON_PADDLE1)
	var found := node.find_children("InputHint", "", true, false)
	for h: Node in found:
		var label := h.get_parent() as Label
		if label.is_visible_in_tree() and "ESC" in label.text.to_upper():
			return false
	return not found.is_empty()
