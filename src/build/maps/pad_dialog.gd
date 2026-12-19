class_name PadDialog
extends RefCounted
## Gamepad in an open editor dialog: BuildPad takes A and the D-pad before the GUI, so
## Godot's own ui_accept and ui_left/right never act on the same press a second time.

const KEYS: Array[JoyButton] = [
	JOY_BUTTON_A,
	JOY_BUTTON_DPAD_LEFT,
	JOY_BUTTON_DPAD_RIGHT,
	JOY_BUTTON_DPAD_UP,
	JOY_BUTTON_DPAD_DOWN
]


static func owns(event: InputEvent, root: Control) -> bool:
	var joy := event as InputEventJoypadButton
	return joy != null and joy.button_index in KEYS and root != null


## Presses the focused control of [param root] (or its first one); false without one.
static func press(root: Control) -> bool:
	if root == null:
		return false
	var focused := root.get_viewport().gui_get_focus_owner()
	if focused == null or not root.is_ancestor_of(focused):
		BuildPad.focus_first(root)
		focused = root.get_viewport().gui_get_focus_owner()
	var b := focused as BaseButton
	if b == null or b.disabled:
		return false
	if b.toggle_mode:
		b.button_pressed = not b.button_pressed
	b.pressed.emit()
	return true
