class_name HomeEditorInput
extends RefCounted
## Keyboard and mouse of the apartment editor: global keys (digits choose the tool, Strg+Z/Y,
## camera keys, G, V, T, F, Esc), then the tool's own keys; the left button goes to the tool,
## the right button turns and tilts the camera when dragged and cancels when only clicked,
## the wheel zooms towards the pointer (Strg+wheel turns the piece while placing).

const CLICK_SLOP := 4.0

var editor: HomeEditor
var _right_at := Vector2.ZERO
var _right_moved := false
var _left_down := false


func handle(event: InputEvent) -> bool:
	if editor.ctx.dock.photo.active:
		return editor.ctx.dock.photo.handle(event)
	return _scene(event)


func _scene(event: InputEvent) -> bool:
	if event is InputEventKey:
		return _key(event as InputEventKey)
	if editor.pad.handle(event):
		return true
	var ctx := editor.ctx
	var mb := event as InputEventMouseButton
	if mb != null:
		ctx.free = mb.alt_pressed
		return _button(mb)
	var mm := event as InputEventMouseMotion
	if mm != null:
		ctx.free = mm.alt_pressed
		if (
			mm.button_mask & MOUSE_BUTTON_MASK_RIGHT
			and mm.position.distance_to(_right_at) > CLICK_SLOP
		):
			_right_moved = true
		if ctx.cam.handle_input(event):
			return true
		if _left_down and not (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_left_down = false
			editor.tool.release(mm.position)
		editor.tool.motion(mm.position)
		return true
	return ctx.cam.handle_input(event)


func _button(mb: InputEventMouseButton) -> bool:
	var tool := editor.tool
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not mb.pressed:
				return true
			var dir := -1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			if (mb.ctrl_pressed or mb.meta_pressed) and tool.ctrl_wheel(dir):
				return true
			editor.ctx.cam.zoom_step(
				float(dir) * mb.factor if mb.factor > 0.0 else float(dir), mb.position
			)
		MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_right_at = mb.position
				_right_moved = false
			elif not _right_moved:
				right_click()
		MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_left_down = true
				if mb.double_click:
					tool.double_click(mb.position)
				else:
					tool.press(mb.position, mb.shift_pressed, mb.alt_pressed)
			elif _left_down:
				_left_down = false
				tool.release(mb.position)
		_:
			return false
	return true


## Right click without dragging: the tool cancels, else the selection goes.
func right_click() -> void:
	if not editor.tool.cancel():
		editor.ctx.clear_selection()


func _key(k: InputEventKey) -> bool:
	var ctx := editor.ctx
	if k.keycode == KEY_ALT or k.physical_keycode == KEY_ALT:
		ctx.free = k.pressed
		editor.tool.motion(ctx.cam.get_viewport().get_mouse_position())
		return false
	if not k.pressed or (k.echo and k.physical_keycode != KEY_R):
		return false
	var focus := ctx.cam.get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		if k.physical_keycode == KEY_ESCAPE:
			focus.release_focus()
		return k.physical_keycode == KEY_ESCAPE
	return _history_key(k) or editor.tool.key(k) or _global_key(k)


## Strg+Z (with Umschalt: redo) and Strg+Y.
func _history_key(k: InputEventKey) -> bool:
	if not (k.ctrl_pressed or k.meta_pressed):
		return false
	if k.physical_keycode == KEY_Z and not k.shift_pressed:
		editor.undo()
	elif k.physical_keycode == KEY_Y or k.physical_keycode == KEY_Z:
		editor.redo()
	else:
		return false
	return true


func _global_key(k: InputEventKey) -> bool:
	var ctx := editor.ctx
	var code := k.physical_keycode
	if code >= KEY_1 and code <= KEY_9 and not k.ctrl_pressed:
		return ctx.dock.choose_index(code - KEY_1)
	match code:
		KEY_ESCAPE:
			escape()
		KEY_Q:
			HomeEditorFx.camera(ctx, &"turn_left")
		KEY_E:
			HomeEditorFx.camera(ctx, &"turn_right")
		KEY_T:
			HomeEditorFx.camera(ctx, &"top")
		KEY_V:
			HomeEditorFx.camera(ctx, &"walls")
		KEY_F:
			HomeEditorFx.focus(ctx)
		KEY_H:
			ctx.dock.photo.toggle()
		KEY_G:
			HomeEditorFx.set_grid(ctx, not ctx.grid_on)
			editor.tool.motion(ctx.cam.get_viewport().get_mouse_position())
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
			ctx.cam.zoom_step(-2.0)
		KEY_MINUS, KEY_KP_SUBTRACT:
			ctx.cam.zoom_step(2.0)
		KEY_L:
			if ctx.wall_uid.is_empty() and not ctx.selection.is_empty():
				editor.store(ctx.selection.duplicate())
		KEY_DELETE, KEY_BACKSPACE:
			if ctx.wall_uid.is_empty():
				ctx.sell_selection()
			else:
				editor.sell_wall()
		_:
			return false
	return true


## Esc: the tool cancels its step, else back to "Auswählen", else the editor closes.
func escape() -> void:
	if editor.tool.cancel():
		return
	if editor.ctx.dock.props.visible:
		editor.ctx.clear_selection()
		return
	if editor.tool_id != &"select":
		editor.set_tool(&"select")
		return
	editor.close()
