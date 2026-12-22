class_name HomeToolWall
extends HomeTool
## Wände: a click sets the start, the wall follows the pointer straight along x or z with
## its length and price at the pointer; the next click builds it and the chain goes on from
## there; double click or right click ends the chain. "Abreißen": a click on an own wall takes
## it away, two clicks span a break-through in a built-in wall.

const HALF_H := 1.15

## "voll", "halb" or "abriss".
var kind := "voll"
var _start: Variant = null
var _end := Vector2.ZERO
var _verdict: Dictionary = {}
var _screen := Vector2.ZERO


func enter(_item: String) -> void:
	kind = ctx.dock.wall_bar.kind
	_start = null


func exit() -> void:
	_start = null
	_hide()


func set_kind(k: String) -> void:
	kind = k
	_start = null
	_hide()
	ctx.hint_changed.emit()


func _hide() -> void:
	ctx.visuals.hide_wall_preview()
	ctx.visuals.marks.set_label("", Vector3.ZERO)
	ctx.visuals.marks.clear_boxes(&"ghost")


## Grid point on the floor under the pointer (null when off the floor).
func grid_point(screen: Vector2) -> Variant:
	var p: Variant = ctx.floor_point(screen)
	if p == null:
		return null
	var lp := p as Vector3
	var step_m := 0.05 if ctx.free else (0.5 if ctx.grid_on else 0.25)
	var hx := ctx.room_size.x * 0.5
	var hz := ctx.room_size.y * 0.5
	var gx := snappedf(lp.x + hx, step_m) - hx
	var gz := snappedf(lp.z + hz, step_m) - hz
	return Vector2(clampf(gx, -hx, hx), clampf(gz, -hz, hz))


static func axis_lock(a: Vector2, b: Vector2) -> Vector2:
	return Vector2(b.x, a.y) if absf(b.x - a.x) >= absf(b.y - a.y) else Vector2(a.x, b.y)


func motion(screen: Vector2) -> void:
	_screen = screen
	if _start == null:
		return
	var pt: Variant = grid_point(screen)
	if pt == null:
		return
	_end = axis_lock(_start as Vector2, pt as Vector2)
	_verdict = ctx.check([_action()])
	var ok := str(_verdict.get("fehler", "")).is_empty()
	var a := _start as Vector2
	var h := HALF_H if kind == "halb" else ctx.room_h * ctx.cam.wall_ratio()
	if kind == "abriss":
		h = 0.08
	ctx.visuals.show_wall_preview(a, _end, h, ok)
	var len_m := a.distance_to(_end)
	var text := ("%.2f m" % len_m).replace(".", ",")
	if ok and int(_verdict.get("kosten", 0)) > 0:
		text += " · " + UiFormat.money(int(_verdict["kosten"]))
	elif not ok:
		text += " · " + str(_verdict["fehler"])
	var col := NeonPalette.MOON if ok else NeonPalette.SIGNAL_RED
	ctx.visuals.marks.set_label(text, Vector3(_end.x, HomeEditorSnap.FLOOR_Y, _end.y), col)
	ctx.hint_changed.emit()


func _action() -> Dictionary:
	var a := _start as Vector2
	if kind == "abriss":
		return {"art": "wand_abreissen", "x0": a.x, "z0": a.y, "x1": _end.x, "z1": _end.y}
	return {
		"art": "wand_bauen",
		"wand_art": kind,
		"tuer": "",
		"x0": a.x,
		"z0": a.y,
		"x1": _end.x,
		"z1": _end.y,
	}


func press(screen: Vector2, _shift: bool, _alt: bool) -> void:
	if kind == "abriss" and _start == null:
		var own := HomeEditorPick.wall_at(ctx, screen, ctx.cam.wall_height(ctx.room_h))
		if not own.is_empty():
			ctx.send({"art": "wand_entfernen", "uid": own}, {"art": "zuruecknehmen", "ziel": own})
			ctx.visuals.pulse(HomeEditorFx.wall_mid(ctx, own), true)
			return
	var pt: Variant = grid_point(screen)
	if pt == null:
		return
	if _start == null:
		_start = pt as Vector2
		motion(screen)
		ctx.hint_changed.emit()
		return
	motion(screen)
	if (_start as Vector2).distance_to(_end) < 0.05:
		return
	if not str(_verdict.get("fehler", "")).is_empty():
		ctx.visuals.deny()
		return
	ctx.send(_action(), {"art": "zuruecknehmen", "ziel": "?"})
	var mid := ((_start as Vector2) + _end) * 0.5
	ctx.visuals.pulse(Vector3(mid.x, HomeEditorSnap.FLOOR_Y, mid.y), kind == "abriss")
	_start = null if kind == "abriss" else _end
	_hide()
	motion(screen)


func double_click(_screen: Vector2) -> void:
	cancel()


func cancel() -> bool:
	if _start == null:
		return false
	_start = null
	_hide()
	ctx.hint_changed.emit()
	return true


func refresh() -> void:
	if _start != null:
		motion(_screen)


func reason() -> String:
	return "" if _start == null else str(_verdict.get("fehler", ""))


func step() -> StringName:
	if kind == "abriss":
		return &"demolish"
	return &"wall_on" if _start != null else &"wall"


func cost() -> int:
	return int(_verdict.get("kosten", 0)) if _start != null else 0
