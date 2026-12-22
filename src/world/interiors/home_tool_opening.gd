class_name HomeToolOpening
extends HomeTool
## Türen & Fenster: the chosen door or window sits on the wall nearest to the pointer
## (outer walls and own full walls) and turns with it by itself. A click builds it.

## Pointer farther than this from every wall: nothing to snap to.
const REACH := 0.9
const SILL := 0.95

var teil := ""
var _at: Dictionary = {}
var _verdict: Dictionary = {}
var _screen := Vector2.ZERO


func enter(item: String) -> void:
	if not item.is_empty():
		choose(item)


func exit() -> void:
	teil = ""
	_at = {}
	ctx.visuals.hide_ghost()


func choose(key: String) -> void:
	teil = key
	ctx.dock.mark_item(key)
	motion(_screen)
	ctx.hint_changed.emit()


func _mode() -> String:
	return "tuer" if teil.begins_with("tuer_") else "fenster"


## Half of the opening along the wall, in the steps the rules know.
func _half() -> float:
	if _mode() == "tuer":  # the opening and its frame ([method HomeFurnishing.door_width])
		return 1.0 if teil == HomeFurnishing.DOOR_DOUBLE else 0.75
	var raw_w := float(ctx.def_of(teil).get("breite", 1.0))
	return 1.0 if raw_w > 1.4 else (0.75 if raw_w > 1.05 else 0.5)


## Wall lines: [a: Vector2, b: Vector2] for the outer walls and own full walls.
func _lines() -> Array:
	var hx := ctx.room_size.x * 0.5
	var hz := ctx.room_size.y * 0.5
	var out: Array = [
		[Vector2(-hx, -hz), Vector2(hx, -hz)],
		[Vector2(-hx, hz), Vector2(hx, hz)],
		[Vector2(-hx, -hz), Vector2(-hx, hz)],
		[Vector2(hx, -hz), Vector2(hx, hz)],
	]
	for raw: Variant in ctx.state.get("waende", []):
		var w := raw as Dictionary
		if str(w.get("art", "")) == "voll":
			(
				out
				. append(
					[
						Vector2(float(w["x0"]), float(w["z0"])),
						Vector2(float(w["x1"]), float(w["z1"])),
					]
				)
			)
	return out


## Nearest spot on a wall line for local point [param p]: `{centre: Vector2, along_x: bool}`.
func snap_to_wall(p: Vector2) -> Dictionary:
	var best := {}
	var best_d := REACH
	var half := _half()
	var step_m := 0.05 if ctx.free else 0.25
	for l: Array in _lines():
		var a: Vector2 = l[0]
		var b: Vector2 = l[1]
		var along_x := absf(b.x - a.x) >= absf(b.y - a.y)
		var lo := (minf(a.x, b.x) if along_x else minf(a.y, b.y)) + half
		var hi := (maxf(a.x, b.x) if along_x else maxf(a.y, b.y)) - half
		if lo > hi:
			continue
		var t := clampf(snappedf(p.x if along_x else p.y, step_m), lo, hi)
		var c := Vector2(t, a.y) if along_x else Vector2(a.x, t)
		var d := c.distance_to(p)
		if d < best_d:
			best_d = d
			best = {"centre": c, "along_x": along_x}
	return best


func motion(screen: Vector2) -> void:
	_screen = screen
	if teil.is_empty():
		return
	var p: Variant = ctx.floor_point(screen)
	_at = {} if p == null else snap_to_wall(Vector2((p as Vector3).x, (p as Vector3).z))
	if _at.is_empty():
		ctx.visuals.hide_ghost()
		return
	_verdict = ctx.check([_action()])
	var ok := str(_verdict.get("fehler", "")).is_empty()
	var c: Vector2 = _at["centre"]
	var y := HomeEditorSnap.FLOOR_Y + (SILL if _mode() == "fenster" else 0.0)
	var rot := 0 if bool(_at["along_x"]) else 1
	var pos := Vector3(c.x, y, c.y)
	ctx.visuals.show_ghost(teil, pos, rot, ok)
	var size := Vector3(_half() * 2.0, 0.01, 0.2) if rot == 0 else Vector3(0.2, 0.01, _half() * 2.0)
	var col := HomeEditorMarks.OK if ok else HomeEditorMarks.BAD
	ctx.visuals.marks.set_boxes(
		&"ghost", [[Vector3(c.x, HomeEditorSnap.FLOOR_Y + 0.012, c.y), size, col]]
	)
	ctx.hint_changed.emit()


func _action() -> Dictionary:
	var c: Vector2 = _at["centre"]
	var h := _half()
	var ax := bool(_at["along_x"])
	return {
		"art": "wand_bauen",
		"wand_art": _mode(),
		"tuer": teil,
		"x0": c.x - h if ax else c.x,
		"z0": c.y if ax else c.y - h,
		"x1": c.x + h if ax else c.x,
		"z1": c.y if ax else c.y + h,
	}


func press(screen: Vector2, _shift: bool, _alt: bool) -> void:
	if teil.is_empty():
		return
	motion(screen)
	if _at.is_empty():
		return
	if not str(_verdict.get("fehler", "")).is_empty():
		ctx.visuals.deny()
		return
	ctx.send(_action(), {"art": "zuruecknehmen", "ziel": "?"})
	var c: Vector2 = _at["centre"]
	ctx.visuals.pulse(Vector3(c.x, HomeEditorSnap.FLOOR_Y, c.y))


func cancel() -> bool:
	if teil.is_empty():
		return false
	teil = ""
	ctx.visuals.hide_ghost()
	ctx.dock.mark_item("")
	ctx.hint_changed.emit()
	return true


func refresh() -> void:
	if not teil.is_empty():
		motion(_screen)


func reason() -> String:
	return "" if _at.is_empty() else str(_verdict.get("fehler", ""))


func step() -> StringName:
	return &"opening" if not teil.is_empty() else &"piece"


func cost() -> int:
	return int(_verdict.get("kosten", 0)) if not _at.is_empty() else 0
