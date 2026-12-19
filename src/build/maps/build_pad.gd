class_name BuildPad
extends RefCounted
## Gamepad in build mode. Joypad events are handled directly, without
## new InputMap actions. Sticks run in [method tick], buttons in [method handle].

## Dead zone and speed (the constants are at the top of the file on purpose).
const DEADZONE := 0.2
const CURSOR_SPEED := 220.0
const PAN_RATE := 1.2
const YAW_RATE := 90.0
const ZOOM_RATE := 250.0
const YAW_STEP := 45.0

var cam: BuildCamera
var dock: BuildDock
var cursor: PadCursor
var active := false
var cursor_position := Vector2.ZERO
var status_text := ""
var status_ttl := 0.0

var undo: Callable
var redo: Callable
var check: Callable
var plan: Callable
var menu: Callable
var toggle_mode: Callable
var cancel: Callable
var focus_root: Callable

var _axes := {}
var _buttons_down := {}
var _focus_repeat := 0.0


func setup(p_cam: BuildCamera, p_dock: BuildDock, p_cursor: PadCursor) -> void:
	cam = p_cam
	dock = p_dock
	cursor = p_cursor
	var rect := p_dock.get_viewport().get_visible_rect()
	cursor_position = rect.size * 0.5
	_visible_size()


## Incoming event; only joypad buttons and real mouse movements matter.
func handle(event: InputEvent, mode: BuildSwitch.Mode) -> bool:
	if mode != BuildSwitch.Mode.BAUEN or not active:
		return false
	var motion := event as InputEventJoypadMotion
	if motion != null:
		_axes[motion.axis] = motion.axis_value
		return true
	var mm := event as InputEventMouseMotion
	if mm != null:
		if not mm.has_meta(&"b6_pad"):
			_use_mouse()
		return false
	var joy := event as InputEventJoypadButton
	if joy == null:
		return false
	return _button(joy)


## Stick-Abfrage je Frame (Kamera, Cursor, Schultertasten, Lenkrad).
func tick(delta: float) -> void:
	if not active or cam == null or dock == null:
		return
	_pan(delta)
	_move_cursor(delta)
	_zoom(delta)
	_focus_repeat = maxf(0.0, _focus_repeat - delta)


## Focus and dead zone live in [PadMath]; only the thin calls stay here.
static func focus_first(root: Control) -> void:
	PadMath.focus_first(root)


static func axis_value(raw: float) -> float:
	return PadMath.axis_value(raw)


static func next_tool(current: StringName, step: int, disabled: Dictionary) -> StringName:
	return PadMath.next_tool(current, step, disabled)


func _visible_size() -> Vector2:
	var vp := dock.get_viewport()
	return Vector2.ZERO if vp == null else vp.get_visible_rect().size


func _use_mouse() -> void:
	if cursor != null and cursor.visible:
		cursor.visible = false
		cursor.queue_redraw()


func _button(joy: InputEventJoypadButton) -> bool:
	var index := joy.button_index
	var pressed := joy.pressed
	if _buttons_down.get(index, false) == pressed:
		return false
	_buttons_down[index] = pressed
	if not pressed:
		if index == JOY_BUTTON_A and _root() == null:
			_click(false)
		return true
	var root := _root()
	if (root == null or root == dock.pad_focus) and BuildDockPad.button(dock, index):
		return true
	match index:
		JOY_BUTTON_A:
			if not _press_focused():
				_click(true)
		JOY_BUTTON_B:
			var fn := cancel
			if fn.is_valid():
				fn.call()
		JOY_BUTTON_X:
			var fn := undo
			if fn.is_valid():
				fn.call()
		JOY_BUTTON_Y:
			var fn := redo
			if fn.is_valid():
				fn.call()
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			_cycle_tool(-1 if index == JOY_BUTTON_LEFT_SHOULDER else 1)
		JOY_BUTTON_START:
			var fn := menu
			if fn.is_valid():
				fn.call()
		JOY_BUTTON_BACK:
			var fn := toggle_mode
			if fn.is_valid():
				fn.call()
		JOY_BUTTON_RIGHT_STICK:
			if plan.is_valid():
				plan.call()
		JOY_BUTTON_DPAD_UP:
			_dpad(Vector2i(0, -1))
		JOY_BUTTON_DPAD_DOWN:
			_dpad(Vector2i(0, 1))
		JOY_BUTTON_DPAD_LEFT:
			_dpad(Vector2i(-1, 0))
		JOY_BUTTON_DPAD_RIGHT:
			_dpad(Vector2i(1, 0))
		_:
			return false
	return true


func _dpad(dir: Vector2i) -> void:
	var root := _root()
	if root != null:
		_move_focus(root, dir)
		return
	if dir.x != 0:
		cam.turn_by(float(dir.x) * YAW_STEP)
		return
	var fn := check if dir.y < 0 else plan
	if fn.is_valid():
		fn.call()


func _move_focus(root: Control, dir: Vector2i) -> void:
	if _focus_repeat > 0.0:
		return
	_focus_repeat = 0.35
	if root.has_method(&"pad_move") and bool(root.call(&"pad_move", dir)):
		return
	var list := PadMath.focus_list(root)
	if list.is_empty():
		return
	var focused: Control = root.get_viewport().gui_get_focus_owner() as Control
	var at := list.find(focused)
	var step := dir.x if dir.x != 0 else dir.y * maxi(1, list.size() / 3)
	if at < 0:
		at = 0 if step > 0 else list.size() - 1
	else:
		at = (at + step + list.size()) % list.size()
	list[at].grab_focus()


func _root() -> Control:
	if not focus_root.is_valid():
		return null
	var root := focus_root.call() as Control
	if root != null and not root.visible:
		return null
	return root


func _press_focused() -> bool:
	var root := _root()
	if root == null:
		return false
	var focused: Control = root.get_viewport().gui_get_focus_owner() as Control
	if focused != null and root.is_ancestor_of(focused):
		return true  # Godot presses it itself through ui_accept (A), once
	focus_first(root)
	focused = root.get_viewport().gui_get_focus_owner()
	if focused is Button and not (focused as Button).disabled:
		BuildDockPad.ate_a(dock)
		(focused as Button).pressed.emit()
		return true
	return false


func _cycle_tool(step: int) -> void:
	var current := _current_tool()
	var disabled := {}
	for id: StringName in PadMath.tool_ids():
		var b := dock.get_tool_button(id)
		disabled[id] = b == null or b.disabled
	var id := next_tool(current, step, disabled)
	_current_tool_set(id)
	dock.tool_selected.emit(id)
	var name := dock.tool_name(id)
	status_text = "Werkzeug: %s" % name
	status_ttl = 2.0
	dock.set_status(status_text)


func _current_tool() -> StringName:
	return dock.current_tool()


func _current_tool_set(id: StringName) -> void:
	dock.set_tool(id)


func _pan(delta: float) -> void:
	var root := _root()
	if root != null:
		var fx := axis_value(float(_axes.get(JOY_AXIS_LEFT_X, 0.0)))
		var fy := axis_value(float(_axes.get(JOY_AXIS_LEFT_Y, 0.0)))
		if absf(fx) > 0.6 or absf(fy) > 0.6:
			var dir := (
				Vector2i(signf(fx) as int, 0)
				if absf(fx) > absf(fy)
				else Vector2i(0, signf(fy) as int)
			)
			_move_focus(root, dir)
		return
	var move := Vector2(
		axis_value(float(_axes.get(JOY_AXIS_LEFT_X, 0.0))),
		axis_value(float(_axes.get(JOY_AXIS_LEFT_Y, 0.0)))
	)
	if move == Vector2.ZERO:
		return
	var step := cam.view_dir(move) * cam.height * PAN_RATE * delta
	cam.pan_by(step)


func _move_cursor(delta: float) -> void:
	var move := Vector2(
		axis_value(float(_axes.get(JOY_AXIS_RIGHT_X, 0.0))),
		axis_value(float(_axes.get(JOY_AXIS_RIGHT_Y, 0.0)))
	)
	if move == Vector2.ZERO:
		return
	var step := move * CURSOR_SPEED * delta
	var size := _visible_size()
	cursor_position.x = clampf(cursor_position.x + step.x, 0.0, size.x)
	cursor_position.y = clampf(cursor_position.y + step.y, 0.0, size.y)
	cursor.visible = true
	cursor.position = cursor_position
	cursor.queue_redraw()
	_emit_motion(step)


func _zoom(delta: float) -> void:
	var lt := axis_value(float(_axes.get(JOY_AXIS_TRIGGER_LEFT, 0.0)))
	var rt := axis_value(float(_axes.get(JOY_AXIS_TRIGGER_RIGHT, 0.0)))
	if is_zero_approx(lt) and is_zero_approx(rt):
		return
	cam.zoom_by((rt - lt) * ZOOM_RATE * delta)


func _emit_motion(step: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = PadMath.to_window(cursor_position, _visible_size())
	e.global_position = e.position
	e.relative = PadMath.to_window(step, _visible_size())
	e.set_meta(&"b6_pad", true)
	Input.parse_input_event(e)


func _click(pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = PadMath.to_window(cursor_position, _visible_size())
	e.global_position = e.position
	e.set_meta(&"b6_pad", true)
	Input.parse_input_event(e)
