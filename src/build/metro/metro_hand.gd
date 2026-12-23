class_name MetroHand
extends RefCounted
## The pointer of the subway tool: finds what lies under it, places stations, draws tracks and
## drags stations and points. Every finished action reports its name through [signal done].

## An action changed the net; [param label] names the undo step.
signal done(label: String)
## A short message for the player.
signal said(text: String)
## Station [param id] was clicked, not moved.
signal picked(id: int)

enum { STATION = 1, POINT = 2, TRACK = 3 }

## Rail top below the surface (m).
const RAIL := -5.95
## Drawing with the button held sets a point every so many meters.
const STROKE := 46.0
## A press that moves less than this many pixels is a click.
const CLICK := 4.0
const SNAP_HALL := 12.0

var native: RefCounted
var m: BuildMode
var view: MetroView
## Placing stations or drawing tracks ([enum BuildMetro.Mode]).
var mode := 0
var length := 64.0
var turn := 0.0
var screen := Vector2.ZERO
## What lies under the pointer: [kind, id, index, distance], empty = nothing.
var hot := PackedFloat64Array()
## Last picture of `MetroNative.refresh`.
var state := {}
var trouble := {}
var dragging := false

var _press_screen := Vector2.ZERO
var _press_at: Variant = null
var _stroke_from := Vector2.ZERO
## Height the pointer works at while it holds something below.
var _plane := NAN


## Pointer on the height being worked at (xz); null if it points at the sky.
func ground() -> Variant:
	var hit: Variant = m.pointer.cam.ground_point(_in_view())
	if hit == null:
		return null
	var p := TerrainBrush.on_surface(m.terrain.field, m.cam, _in_view(), hit as Vector2)
	if is_nan(_plane) and view.soft() <= 0.0:
		return p
	var street := float(native.call(&"surface", p))
	var y := _plane if not is_nan(_plane) else street + RAIL
	return _at_height(lerpf(street, y, view.soft()))


## Hands the pointer to the running action and computes the new picture.
func follow() -> void:
	var at: Variant = ground()
	if at == null:
		return
	var p: Vector2 = at
	var free := Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META)
	if dragging:
		native.call(&"drag_to", p, reach(), free)
	elif is_drawing():
		native.call(&"draw_to", p, reach(), Input.is_key_pressed(KEY_SHIFT), free)
		_stroke(p)
	else:
		_find(p)
		if mode == BuildMetro.Mode.BAHNHOF and not is_over(STATION):
			native.call(&"hall_to", p, SNAP_HALL, length, turn, true, free)
		else:
			native.call(&"cancel")
	look()


## Reads the picture without moving anything.
func look() -> void:
	state = native.call(&"refresh")
	trouble = {}
	if mode == BuildMetro.Mode.BAHNHOF:
		trouble = native.call(&"trouble", 0.0)


## Looks for the next place where the station would fit (the pointer rests).
func look_around(far: float) -> void:
	if bool(trouble.get("error", false)):
		trouble = native.call(&"trouble", far)


func reach() -> float:
	return RoadSnap.radius_for(m.cam.height) * 1.3


func is_drawing() -> bool:
	return bool(native.call(&"is_drawing"))


func is_over(kind: int) -> bool:
	return hot.size() >= 4 and int(hot[0]) == kind


## Nothing in the picture is only a wish.
func is_idle() -> bool:
	return (
		not dragging and not is_drawing() and (mode != BuildMetro.Mode.BAHNHOF or is_over(STATION))
	)


## Track being worked on; 0 = none.
func track() -> int:
	if int(state.get("track", 0)) > 0:
		return int(state["track"])
	return int(hot[1]) if is_over(POINT) or is_over(TRACK) else 0


func press() -> void:
	follow()
	var at: Variant = ground()
	if at == null:
		return
	var p: Vector2 = at
	_press_screen = screen
	if is_drawing():
		_hold(p)
		if native.call(&"draw_click"):
			_finished("Strecke", p)
		else:
			pulse(state["pos"] as Vector2, 6.0)
	elif mode == BuildMetro.Mode.STRECKE and _starts_track():
		if native.call(&"draw_start", p, reach()):
			_hold(p)
			pulse(p, 6.0)
		else:
			_grab(p)
	elif is_over(STATION) or (mode == BuildMetro.Mode.STRECKE and not hot.is_empty()):
		_grab(p)
	elif mode == BuildMetro.Mode.BAHNHOF:
		_place()


func release() -> void:
	if dragging:
		_drop()
	elif _press_at != null and is_drawing():
		var p: Variant = ground()
		if p != null and (p as Vector2).distance_to(_press_at as Vector2) > STROKE * 0.5:
			if native.call(&"draw_click"):
				_finished("Strecke", p as Vector2)
			else:
				finish()
	_press_at = null


## Ends the track being drawn; false if there is none.
func finish() -> bool:
	if not is_drawing():
		return false
	native.call(&"draw_finish")
	_finished("Strecke", state["pos"] as Vector2)
	return true


func back() -> bool:
	return is_drawing() and (native.call(&"draw_back") or true)


## Drops the running action; false if there is none.
func cancel() -> bool:
	var busy := dragging or is_drawing()
	dragging = false
	_press_at = null
	_plane = NAN
	native.call(&"cancel")
	return busy


func pulse(p: Vector2, radius: float, away := false) -> void:
	var juice := m.houses.house.juice
	if juice != null:
		var color := NeonPalette.NEON_ORANGE if away else NeonPalette.NEON_CYAN
		juice.pulse(p, color, radius, away)


func _place() -> void:
	if bool(state["blocked"]):
		said.emit("Hier passt kein Bahnhof")
		return
	if bool(trouble.get("error", false)):
		said.emit("%s. %s" % [trouble["text"], trouble["advice"]])
		return
	native.call(&"hall_click")
	_finished("Bahnhof", state["pos"] as Vector2)


func _grab(p: Vector2) -> void:
	_plane = _height_of(hot)
	var at: Variant = ground()
	native.call(&"drag_start", hot, p if at == null else at)
	dragging = true


func _drop() -> void:
	var station := is_over(STATION)
	var clicked := screen.distance_to(_press_screen) < CLICK
	if clicked or bool(trouble.get("error", false)):
		var why := "" if clicked else "%s. %s" % [trouble["text"], trouble["advice"]]
		cancel()
		if not why.is_empty():
			said.emit(why)
		elif station:
			picked.emit(int(hot[1]))
		return
	dragging = false
	_plane = NAN
	native.call(&"drag_end")
	_finished("Bahnhof verschieben" if station else "Strecke ändern", state["pos"] as Vector2)


func _finished(label: String, p: Vector2) -> void:
	_press_at = null
	pulse(p, 13.0)
	done.emit(label)


func _hold(p: Vector2) -> void:
	_press_at = p
	_stroke_from = p


## A track drawn in one go: a point every [constant STROKE] m.
func _stroke(p: Vector2) -> void:
	if _press_at == null or p.distance_to(_stroke_from) < STROKE:
		return
	_stroke_from = p
	if native.call(&"draw_click"):
		_finished("Strecke", p)


## Free ground, a station or an open end starts a track; everything else gets dragged.
func _starts_track() -> bool:
	if hot.is_empty() or is_over(STATION):
		return true
	return is_over(POINT) and native.call(&"is_open_end", hot)


func _find(p: Vector2) -> void:
	var r := reach() * 0.8
	if view.soft() < 0.5:
		hot = native.call(&"pick", p, r)
		return
	var from := m.cam.project_ray_origin(_in_view())
	var dir := m.cam.project_ray_normal(_in_view())
	hot = native.call(&"pick_ray", from, dir, r)


## Only a station counts under the pointer.
func find_hall(p: Vector2) -> void:
	_find(p)
	if not is_over(STATION):
		hot.clear()


## Rail top of [param what] as `pick_ray` gave it; NAN above the ground.
func _height_of(what: PackedFloat64Array) -> float:
	return what[4] if what.size() > 4 else NAN


func _in_view() -> Vector2:
	var sv := m.pointer.sv
	return screen * Vector2(sv.size) / sv.get_tree().root.get_visible_rect().size


func _at_height(y: float) -> Variant:
	var from := m.cam.project_ray_origin(_in_view())
	var dir := m.cam.project_ray_normal(_in_view())
	if dir.y > -0.01:
		return null
	var at := from + dir * ((y - from.y) / dir.y)
	return Vector2(at.x, at.z)
