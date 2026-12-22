class_name ToolKeys
extends RefCounted
## The one key scheme of all map editor tools. [method action] turns an event into an action;
## [BuildInput] hands it to the active tool (`act(name, arg)`), so no tool reads keys itself:
## `mode` Shift+digit · `finish` Enter or right click · `back` Backspace · `turn` R
## (Shift: fine) · `size` +/− or Page Up/Down · `delete` Del · `reroll` N · `all` F.
## Esc, and B on the gamepad, is [method BuildInput.cancel_step].

const MODE_KEYS: Array[Key] = TerrainModeRow.KEYS


## [name, argument] for [param event]; empty if it is no tool action.
static func action(event: InputEvent) -> Array:
	var mb := event as InputEventMouseButton
	if mb != null:
		var right := mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT
		return [&"finish", 0] if right else []
	var key := event as InputEventKey
	if key == null or not key.pressed or key.ctrl_pressed or key.meta_pressed:
		return []
	if not (key.shift_pressed and MODE_KEYS.has(key.physical_keycode)):
		var size := _size(key)
		if size != 0:
			return [&"size", size]  # may repeat while held
	return [] if key.echo else _single(key)


static func _single(key: InputEventKey) -> Array:
	var i := MODE_KEYS.find(key.physical_keycode)
	if i >= 0:
		return [&"mode", i] if key.shift_pressed else []
	match key.physical_keycode:
		KEY_ENTER, KEY_KP_ENTER:
			return [&"finish", 0]
		KEY_BACKSPACE:
			return [&"back", 0]
		KEY_R:
			return [&"turn", 1 if key.shift_pressed else 0]
		KEY_DELETE:
			return [&"delete", 0]
		KEY_N:
			return [&"reroll", 0]
		KEY_F:
			return [&"all", 0]
	return []


## +1 for "+" or Page Up, −1 for "−" or Page Down (by the printed key, so it works on every
## keyboard layout); 0 otherwise.
static func _size(key: InputEventKey) -> int:
	match key.physical_keycode:
		KEY_PAGEUP:
			return 1
		KEY_PAGEDOWN:
			return -1
	match key.keycode:
		KEY_PLUS, KEY_KP_ADD, KEY_EQUAL:
			return 1
		KEY_MINUS, KEY_KP_SUBTRACT:
			return -1
	return 0
