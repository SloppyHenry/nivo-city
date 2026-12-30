extends SceneTree
## Mouse and keys as real input events, for metro_editor_run.gd.

var _held := false


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	if _held:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	_mouse(e)


func _button(p: Vector2, down: bool) -> void:
	_held = down
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	_mouse(e)


func _click(p: Vector2) -> void:
	_move(p)
	await _frames(3)
	_button(p, true)
	await _frames(1)
	_button(p, false)
	await _frames(3)


func _drag(from: Vector2, to: Vector2) -> void:
	_move(from)
	await _frames(3)
	_button(from, true)
	await _frames(2)
	for i: int in 10:
		_move(from.lerp(to, (i + 1) / 10.0))
		await _frames(2)
	await _frames(20)
	_button(to, false)
	await _frames(3)


func _key(code: Key, ctrl := false, shift := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		e.shift_pressed = shift
		root.push_input(e)
	await _frames(2)
