class_name HomeToolSelect
extends HomeTool
## Auswählen: a click selects (properties open), Shift+click adds or removes, pressing and
## dragging moves the selection ([HomeEditorDrag]), Alt+drag copies it, dragging on empty
## floor spans a frame. R turns, Strg+D duplicates, Entf sells, Esc or right click cancels.

var _press := Vector2.ZERO
var _down := false
var _shift := false
var _alt := false
var _hit := ""
var _drag: HomeEditorDrag
var _frame := false


func exit() -> void:
	_end_drag(true)
	_frame = false
	_down = false
	ctx.dock.set_marquee(Rect2())


func press(screen: Vector2, shift: bool, alt: bool) -> void:
	_press = screen
	_down = true
	_shift = shift
	_alt = alt
	_hit = HomeEditorPick.piece_at(ctx, screen)
	if _hit.is_empty():
		return
	var sel := ctx.selection.duplicate()
	if shift:
		if sel.has(_hit):
			sel.erase(_hit)
		else:
			sel.append(_hit)
		ctx.select(sel)
	elif not sel.has(_hit):
		ctx.select_one(_hit)


func motion(screen: Vector2) -> void:
	if not _down:
		return
	if _drag == null and not _frame and screen.distance_to(_press) > HomeEditorPick.DRAG_START:
		if not _hit.is_empty() and ctx.selection.has(_hit):
			_start_drag()
		elif _hit.is_empty():
			_frame = true
	if _drag != null:
		_drag.motion(screen)
		ctx.hint_changed.emit()
	elif _frame:
		ctx.dock.set_marquee(HomeEditorPick.rect_of(_press, screen))


func _start_drag() -> void:
	var order: Array[String] = [_hit]
	for u: String in ctx.selection:
		if u != _hit:
			order.append(u)
	_drag = HomeEditorDrag.new(ctx, order, _alt, _press)


func release(screen: Vector2) -> void:
	if not _down:
		return
	_down = false
	if _drag != null:
		_finish_drag()
	elif _frame:
		_frame = false
		ctx.dock.set_marquee(Rect2())
		var found := HomeEditorPick.in_rect(ctx, HomeEditorPick.rect_of(_press, screen))
		if _shift:
			for u: String in ctx.selection:
				if not found.has(u):
					found.append(u)
		ctx.select(found)
	elif _hit.is_empty() and not _shift:
		_click_empty(screen)


func _click_empty(screen: Vector2) -> void:
	var wall := HomeEditorPick.wall_at(ctx, screen, ctx.cam.wall_height(ctx.room_h))
	ctx.select_one("")
	if not wall.is_empty():
		ctx.wall_uid = wall
		ctx.selection_changed.emit()


func _finish_drag() -> void:
	var d := _drag
	if not d.valid():
		ctx.visuals.deny()
		_end_drag(true)
		return
	var acts := d.actions()
	var undo := d.undo_actions()
	_end_drag(d.copy)
	ctx.send_all(acts, undo)
	for a: Dictionary in acts:
		ctx.visuals.pulse(Vector3(float(a["x"]), float(a["y"]), float(a["z"])))
	ctx.hint_changed.emit()


func _end_drag(restore: bool) -> void:
	if _drag == null:
		return
	if restore:
		_drag.restore()
	else:
		ctx.visuals.marks.clear_boxes(&"ghost")
		ctx.visuals.marks.set_guides([])
	_drag = null


func cancel() -> bool:
	if _drag != null:
		_end_drag(true)
		_down = false
		ctx.hint_changed.emit()
		return true
	if _frame:
		_frame = false
		_down = false
		ctx.dock.set_marquee(Rect2())
		return true
	if not ctx.selection.is_empty() or not ctx.wall_uid.is_empty():
		ctx.clear_selection()
		return true
	return false


func key(k: InputEventKey) -> bool:
	match k.physical_keycode:
		KEY_R:
			if _drag != null:
				_drag.turn(-1 if k.shift_pressed else 1)
				_drag.motion(ctx.cam.get_viewport().get_mouse_position())
			else:
				turn_selection(-1 if k.shift_pressed else 1)
		KEY_D:
			if not k.ctrl_pressed and not k.meta_pressed:
				return false
			ctx.duplicate_selection()
		_:
			return false
	return true


## Turns a single selected piece by a quarter in place (if the rules allow it).
func turn_selection(dir: int) -> void:
	if ctx.selection.size() != 1:
		return
	var p := ctx.piece(ctx.selection[0])
	if p.is_empty() or not str(p.get("wand", "")).is_empty():
		return
	var a := HomeEditorCtx.move_action(p)
	a["rot"] = posmod(int(p.get("rot", 0)) + dir, 4)
	a["auf"] = str(p.get("auf", ""))
	var verdict := ctx.check([a])
	if not str(verdict.get("fehler", "")).is_empty():
		ctx.dock.toast(str(verdict["fehler"]), true)
		ctx.visuals.deny()
		return
	ctx.send(a, HomeEditorCtx.move_action(p))


func refresh() -> void:
	if _drag != null and not _down:
		_end_drag(true)


## Reason why the drag is refused ("" when fine).
func reason() -> String:
	return _drag.reason() if _drag != null else ""


func step() -> StringName:
	return &"select_on" if not ctx.selection.is_empty() or _drag != null else &"select"


func cost() -> int:
	return _drag.cost() if _drag != null else 0


func pad_turn() -> bool:
	if ctx.selection.is_empty():
		return false
	turn_selection(1)
	return true


func pad_sell() -> bool:
	if ctx.selection.is_empty():
		return false
	ctx.sell_selection()
	return true
