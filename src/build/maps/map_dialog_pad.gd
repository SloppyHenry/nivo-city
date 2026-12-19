class_name MapDialogPad
extends RefCounted
## Gamepad in the map dialogs (settings, publishing): the open dialog takes D-pad, A and B
## itself in `_input`, before Godot's ui_* focus moves and before [BuildPad], so each press
## moves or presses exactly once. Left/right step through the buttons, up/down change the row.

## Tolerance (px) for "same row" when stepping up and down.
const ROW_SLACK := 4.0


## Handles [param event] for the open [param dialog]; [param close] runs on B.
## True if the event was used up (the caller marks it handled).
static func handle(dialog: Control, event: InputEvent, close: Callable) -> bool:
	var joy := event as InputEventJoypadButton
	if not dialog.visible or joy == null:
		return false
	match joy.button_index:
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			if joy.pressed:
				step(dialog, _dir(joy.button_index))
		JOY_BUTTON_A:
			var b := dialog.get_viewport().gui_get_focus_owner() as Button
			if joy.pressed and b != null and dialog.is_ancestor_of(b) and not b.disabled:
				b.pressed.emit()
		JOY_BUTTON_B:
			if joy.pressed:
				close.call()
		_:
			return false
	return true


## Moves the focus one button on in direction [param dir] (wraps around).
static func step(dialog: Control, dir: Vector2i) -> void:
	var list := PadMath.focus_list(dialog)
	if list.is_empty():
		return
	var at := list.find(dialog.get_viewport().gui_get_focus_owner())
	if at < 0:
		list[0].grab_focus()
		return
	if dir.x != 0:
		list[(at + dir.x + list.size()) % list.size()].grab_focus()
		return
	var y := _row_y(list[at])
	for i: int in range(1, list.size()):
		var b := list[(at + dir.y * i + list.size()) % list.size()]
		if absf(_row_y(b) - y) > ROW_SLACK:
			b.grab_focus()
			return


static func _row_y(c: Control) -> float:
	return c.get_global_rect().get_center().y


static func _dir(button: int) -> Vector2i:
	match button:
		JOY_BUTTON_DPAD_LEFT:
			return Vector2i(-1, 0)
		JOY_BUTTON_DPAD_RIGHT:
			return Vector2i(1, 0)
		JOY_BUTTON_DPAD_UP:
			return Vector2i(0, -1)
	return Vector2i(0, 1)
