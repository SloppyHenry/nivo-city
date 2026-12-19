class_name HomeEditorPad
extends RefCounted
## Gamepad (Steam Deck) in the apartment editor, laid out like the map editor ([BuildPad]):
## left stick pans, right stick moves a crosshair, LT/RT zoom, A clicks at the crosshair,
## B cancels, X turns, Y sells, LB/RB cycle the tools, D-pad left/right turns the camera,
## up toggles the top view, down enters the cards or the properties (then D-pad moves,
## A takes, B leaves), Back undoes, Start finishes, R3 centres on the selection.

const CURSOR_SPEED := 220.0
const PAN_RATE := 4.0
const ZOOM_RATE := 3.0

var editor: HomeEditor
var cursor_position := Vector2.ZERO
var _cursor: PadCursor
var _axes := {}
var _down := {}
var _focus_repeat := 0.0


func handle(event: InputEvent) -> bool:
	var motion := event as InputEventJoypadMotion
	if motion != null:
		_axes[motion.axis] = motion.axis_value
		return true
	var joy := event as InputEventJoypadButton
	if joy == null:
		if event is InputEventMouseMotion and _cursor != null:
			_cursor.visible = false
		return false
	if bool(_down.get(joy.button_index, false)) == joy.pressed:
		return true
	_down[joy.button_index] = joy.pressed
	if joy.pressed:
		_press(joy.button_index)
	elif joy.button_index == JOY_BUTTON_A and editor.ctx.dock.pad_focus == null:
		editor.tool.release(cursor_position)
	return true


func tick(delta: float) -> void:
	if editor == null or not editor.active:
		return
	_focus_repeat = maxf(0.0, _focus_repeat - delta)
	var cam := editor.ctx.cam
	var pan := Vector2(_axis(JOY_AXIS_LEFT_X), _axis(JOY_AXIS_LEFT_Y))
	if pan != Vector2.ZERO:
		if editor.ctx.dock.pad_focus != null:
			_stick_focus(pan)
		else:
			cam.pan(pan * PAN_RATE * delta)
	var zoom := _axis(JOY_AXIS_TRIGGER_RIGHT) - _axis(JOY_AXIS_TRIGGER_LEFT)
	if not is_zero_approx(zoom):
		cam.zoom_step(-zoom * ZOOM_RATE * delta * 10.0)
	var move := Vector2(_axis(JOY_AXIS_RIGHT_X), _axis(JOY_AXIS_RIGHT_Y))
	if move != Vector2.ZERO:
		_move_cursor(move * CURSOR_SPEED * delta)


func _axis(a: JoyAxis) -> float:
	return PadMath.axis_value(float(_axes.get(a, 0.0)))


func _move_cursor(step: Vector2) -> void:
	var dock := editor.ctx.dock
	var size := dock.get_viewport().get_visible_rect().size
	if _cursor == null or not is_instance_valid(_cursor):
		_cursor = PadCursor.new()
		dock.add_child(_cursor)
		cursor_position = size * 0.5
	cursor_position = (cursor_position + step).clamp(Vector2.ZERO, size)
	_cursor.visible = true
	_cursor.position = cursor_position / dock.ui_scale
	_cursor.queue_redraw()
	editor.tool.motion(cursor_position)


func _press(index: JoyButton) -> void:
	var dock := editor.ctx.dock
	if dock.pad_focus != null and _in_focus(index):
		return
	match index:
		JOY_BUTTON_A:
			editor.tool.press(cursor_position, false, false)
		JOY_BUTTON_B:
			editor.input.escape()
		JOY_BUTTON_X:
			if not editor.tool.pad_turn():
				editor.ctx.cam.turn(90.0)
		JOY_BUTTON_Y:
			editor.tool.pad_sell()
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			_cycle(-1 if index == JOY_BUTTON_LEFT_SHOULDER else 1)
		JOY_BUTTON_DPAD_LEFT:
			editor.ctx.cam.turn(-90.0)
		JOY_BUTTON_DPAD_RIGHT:
			editor.ctx.cam.turn(90.0)
		JOY_BUTTON_DPAD_UP:
			HomeEditorFx.camera(editor.ctx, &"top")
		JOY_BUTTON_DPAD_DOWN:
			dock.enter_pad_focus()
		JOY_BUTTON_BACK:
			editor.undo()
		JOY_BUTTON_START:
			editor.close()
		JOY_BUTTON_RIGHT_STICK:
			HomeEditorFx.focus(editor.ctx)
		JOY_BUTTON_LEFT_STICK:
			HomeEditorFx.camera(editor.ctx, &"walls")


## Buttons while the cards or the properties hold the focus; true if used.
func _in_focus(index: JoyButton) -> bool:
	var dock := editor.ctx.dock
	match index:
		JOY_BUTTON_A:
			var f := dock.get_viewport().gui_get_focus_owner() as Button
			if f != null and dock.pad_focus.is_ancestor_of(f) and not f.disabled:
				f.pressed.emit()
		JOY_BUTTON_B:
			dock.leave_pad_focus()
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			var d := {
				JOY_BUTTON_DPAD_LEFT: Vector2i(-1, 0),
				JOY_BUTTON_DPAD_RIGHT: Vector2i(1, 0),
				JOY_BUTTON_DPAD_UP: Vector2i(0, -1),
				JOY_BUTTON_DPAD_DOWN: Vector2i(0, 1),
			}
			_move_focus(d[index] as Vector2i)
		_:
			return false
	return true


func _stick_focus(v: Vector2) -> void:
	if absf(v.x) < 0.6 and absf(v.y) < 0.6:
		return
	var dir := (
		Vector2i(int(signf(v.x)), 0) if absf(v.x) > absf(v.y) else Vector2i(0, int(signf(v.y)))
	)
	_move_focus(dir)


func _move_focus(dir: Vector2i) -> void:
	if _focus_repeat > 0.0:
		return
	_focus_repeat = 0.2
	var root := editor.ctx.dock.pad_focus
	var list := PadMath.focus_list(root)
	if list.is_empty():
		return
	var at := list.find(root.get_viewport().gui_get_focus_owner() as Button)
	var step := dir.x if dir.x != 0 else dir.y * 4
	at = 0 if at < 0 else posmod(at + step, list.size())
	list[at].grab_focus()


func _cycle(step: int) -> void:
	var ids: Array = HomeEditorItems.TOOLS.map(func(t: Array) -> StringName: return t[0])
	var at := ids.find(editor.tool_id)
	editor.set_tool(ids[posmod(at + step, ids.size())] as StringName)
	editor.ctx.dock.toast("Werkzeug: " + HomeEditorItems.tool_name(editor.tool_id))
