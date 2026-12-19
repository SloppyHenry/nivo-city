class_name HomeToolSell
extends HomeTool
## Verkaufen: a click sells the piece (or own wall) under the pointer, dragging spans a
## frame and shows the refund of everything inside before the button is let go.
## With Shift held the pieces go into the furniture storage instead (Einlagern).
## Also the pipette: with [member pipette] a click takes part and colour of a piece instead.

## Pipette mode: a click hands the piece to placing ([signal HomeEditorCtx.pipette_taken]).
var pipette := false
var _press := Vector2.ZERO
var _down := false
var _frame := false
var _inside: Array[String] = []
var _verdict: Dictionary = {}
var _hover := ""
## Shift on press: store instead of sell.
var _store := false


func _init(p_ctx: HomeEditorCtx, p_pipette: bool) -> void:
	super(p_ctx)
	pipette = p_pipette


func exit() -> void:
	_down = false
	_frame = false
	_inside.clear()
	_verdict = {}
	_hover = ""
	ctx.dock.set_marquee(Rect2())
	ctx.visuals.marks.clear_outline()


func press(screen: Vector2, shift: bool, _alt: bool) -> void:
	_press = screen
	_down = true
	_store = shift and not pipette


func motion(screen: Vector2) -> void:
	if _down and not pipette and screen.distance_to(_press) > HomeEditorPick.DRAG_START:
		_frame = true
	if _frame:
		var rect := HomeEditorPick.rect_of(_press, screen)
		ctx.dock.set_marquee(rect, true)
		_inside = HomeEditorPick.in_rect(ctx, rect)
		_verdict = ctx.check(HomeEditorPick.sell_actions(ctx, _inside))
		_mark(_inside)
		ctx.hint_changed.emit()
		return
	var uid := HomeEditorPick.piece_at(ctx, screen)
	if uid != _hover:
		_hover = uid
		var one: Array[String] = []
		if not uid.is_empty():
			one.append(uid)
		_verdict = {} if pipette else ctx.check(HomeEditorPick.sell_actions(ctx, one))
		_mark(one)
		ctx.hint_changed.emit()


func _mark(uids: Array[String]) -> void:
	var nodes: Array[Node3D] = []
	for u: String in uids:
		var n := ctx.piece_node(u)
		if n != null:
			nodes.append(n)
	var col := NeonPalette.NEON_CYAN if pipette else NeonPalette.SIGNAL_RED
	ctx.visuals.marks.outline(nodes, col)


func release(screen: Vector2) -> void:
	if not _down:
		return
	_down = false
	if _frame:
		_frame = false
		ctx.dock.set_marquee(Rect2())
		_sell(_inside)
		return
	var uid := HomeEditorPick.piece_at(ctx, screen)
	if pipette:
		if not uid.is_empty():
			ctx.take_piece(uid)
		return
	if not uid.is_empty():
		var one: Array[String] = [uid]
		_sell(one)
		return
	var wall := HomeEditorPick.wall_at(ctx, screen, ctx.cam.wall_height(ctx.room_h))
	if not wall.is_empty():
		ctx.send({"art": "wand_entfernen", "uid": wall}, {"art": "zuruecknehmen", "ziel": wall})


func _sell(uids: Array[String]) -> void:
	ctx.visuals.marks.clear_outline()
	if _store:
		ctx.store(uids)
	else:
		ctx.sell(uids)
	_inside.clear()
	_hover = ""
	_verdict = {}


func cancel() -> bool:
	if not _frame:
		return false
	_frame = false
	_down = false
	ctx.dock.set_marquee(Rect2())
	ctx.visuals.marks.clear_outline()
	return true


func refresh() -> void:
	_hover = ""


func step() -> StringName:
	return &"pipette" if pipette else &"verkaufen"


func cost() -> int:
	return 0 if _store and _down else -int(_verdict.get("erstattung", 0))
