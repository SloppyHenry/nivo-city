class_name HomeToolPlace
extends HomeTool
## Möbel, Deko & Pflanzen, Licht: the chosen catalog piece follows the pointer as a
## see-through preview with its footprint, cyan when the Rust rules would take it, red with
## the reason in the status line when not. A click buys it; the piece stays chosen for more.

## Catalog piece in hand ("" = choose a card first).
var teil := ""
var farbe := "standard"
## Picture of a frame taken with the pipette ("" = the rules choose one).
var motiv := ""
var rot := 0
var wall_y := 1.2
var _at: Dictionary = {}
var _verdict: Dictionary = {}
var _check_key := ""
var _screen := Vector2.ZERO


func enter(item: String) -> void:
	if not item.is_empty():
		choose(item)


func exit() -> void:
	teil = ""
	_at = {}
	ctx.visuals.hide_ghost()


func choose(key: String) -> void:
	if teil != key:
		rot = 0
		farbe = "standard"
		motiv = ""
	teil = key
	_check_key = ""
	ctx.dock.mark_item(key)
	motion(_screen)
	ctx.hint_changed.emit()


## Takes a piece with its colour (pipette, duplicate).
func take(key: String, p_farbe: String, p_rot: int) -> void:
	choose(key)
	farbe = p_farbe
	rot = p_rot
	motion(_screen)


## Takes a placed piece (state entry) to set more of it.
func take_piece(p: Dictionary) -> void:
	take(str(p["teil"]), str(p.get("farbe", "standard")), int(p.get("rot", 0)))
	motiv = str(p.get("motiv", ""))
	ctx.dock.toast("%s übernommen" % str(ctx.def_of(teil).get("name", "Teil")))


func motion(screen: Vector2) -> void:
	_screen = screen
	if teil.is_empty():
		return
	_at = HomeEditorLocate.piece(ctx, screen, teil, rot, wall_y, [])
	if not bool(_at.get("ok", false)):
		ctx.visuals.hide_ghost()
		return
	if not str(_at["wand"]).is_empty():
		rot = int(_at["rot"])
		wall_y = (_at["pos"] as Vector3).y
	_judge()
	_show()


func _judge() -> void:
	var act := HomeEditorLocate.place_action(teil, _at, farbe)
	var key := JSON.stringify(act)
	if key == _check_key:
		return
	_check_key = key
	_verdict = ctx.check([act])
	ctx.hint_changed.emit()


func _show() -> void:
	var ok := valid()
	var pos: Vector3 = _at["pos"]
	var def := ctx.def_of(teil)
	ctx.visuals.show_ghost(teil, pos, int(_at["rot"]), ok)
	var col := HomeEditorMarks.OK if ok else HomeEditorMarks.BAD
	ctx.visuals.marks.set_boxes(
		&"ghost", [HomeEditorMarks.box_of(def, pos, int(_at["rot"]), str(_at["wand"]), col)]
	)
	ctx.visuals.marks.set_guides(_at.get("guides", []) as Array)


func valid() -> bool:
	return bool(_at.get("ok", false)) and str(_verdict.get("fehler", "")).is_empty()


## Reason why the spot is refused ("" when it is fine).
func reason() -> String:
	return str(_verdict.get("fehler", "")) if bool(_at.get("ok", false)) else ""


func press(screen: Vector2, _shift: bool, _alt: bool) -> void:
	if teil.is_empty():
		return
	motion(screen)
	if not bool(_at.get("ok", false)):
		return
	if not valid():
		ctx.visuals.deny()
		return
	var act := HomeEditorLocate.place_action(teil, _at, farbe)
	act["motiv"] = motiv
	ctx.send(act, {"art": "zuruecknehmen", "ziel": "?"})
	ctx.visuals.pulse(_at["pos"] as Vector3)
	_check_key = ""


func cancel() -> bool:
	if teil.is_empty():
		return false
	teil = ""
	ctx.visuals.hide_ghost()
	ctx.dock.mark_item("")
	ctx.hint_changed.emit()
	return true


func key(k: InputEventKey) -> bool:
	if teil.is_empty():
		return false
	match k.physical_keycode:
		KEY_R:
			turn(-1 if k.shift_pressed else 1)
		KEY_UP, KEY_PAGEUP:
			_lift(0.1)
		KEY_DOWN, KEY_PAGEDOWN:
			_lift(-0.1)
		_:
			return false
	return true


func ctrl_wheel(step_dir: int) -> bool:
	if teil.is_empty():
		return false
	turn(step_dir)
	return true


func turn(dir: int) -> void:
	if str(_at.get("wand", "")).is_empty():
		rot = posmod(rot + dir, 4)
		motion(_screen)


func _lift(dy: float) -> void:
	wall_y = clampf(wall_y + dy, HomeEditorSnap.WALL_MIN_Y, ctx.room_h - 0.3)
	motion(_screen)


func refresh() -> void:
	_check_key = ""
	if not teil.is_empty():
		motion(_screen)


func step() -> StringName:
	return &"piece_on" if not teil.is_empty() else &"piece"


func cost() -> int:
	return ctx.price_of(teil) if not teil.is_empty() and stored() == 0 else 0


func stored() -> int:
	return int(HomeEditorItems.stock.get(teil, 0)) if not teil.is_empty() else 0


func pad_turn() -> bool:
	if teil.is_empty():
		return false
	turn(1)
	return true
