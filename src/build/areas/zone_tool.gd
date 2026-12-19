class_name ZoneTool
extends RefCounted
## Zone tool logic on the map data (no scene, testable): draw a zone as a polygon (clicks,
## Enter or a click on the first point closes it), paint it with a round brush (strokes merge
## into the selected zone or start a new one), edit it (drag a corner, delete a corner or the
## zone) and change its properties. Every change is one undo step.

signal changed
signal message(text: String)

enum Mode { VIELECK, PINSEL, BEARBEITEN }
const MODE_NAMES: Array[String] = ["Vieleck", "Pinsel", "Bearbeiten"]
const BRUSH_SIDES := 12

var map: MapData
var history: BuildHistory
var mode: Mode = Mode.VIELECK
## Kind of new zones.
var kind := "wohnen"
var brush := 25.0
## Pick distance for corners in m (the editor scales it with the camera height).
var pick := 4.0
## Selected zone (-1 none) and selected corner of it (-1 none).
var sel := -1
var corner := -1
var draft := PackedVector2Array()

var _stroke := {}
var _stroke_before := {}
var _drag := false


## Left button down at ground point [param p].
func press(p: Vector2) -> void:
	match mode:
		Mode.VIELECK:
			if draft.size() >= 3 and p.distance_to(draft[0]) <= pick:
				finish()
			else:
				draft.append(p)
				changed.emit()
		Mode.PINSEL:
			_stroke = MapState.capture(map)
			if sel < 0 or sel >= map.zones.size():
				sel = -1
			stamp(p)
		Mode.BEARBEITEN:
			_pick(p)


## Pointer moved to [param p] (with the button held: brush stroke or corner drag).
func motion(p: Vector2, held: bool) -> void:
	if not held:
		return
	if mode == Mode.PINSEL and not _stroke.is_empty():
		stamp(p)
	elif mode == Mode.BEARBEITEN and _drag and sel >= 0 and corner >= 0:
		map.zones[sel]["punkte"][corner] = [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]
		changed.emit()


## Left button up: ends a brush stroke or corner drag as one undo step.
func release() -> void:
	if not _stroke.is_empty():
		_record("Zone malen", _stroke)
		_stroke = {}
	if _drag:
		_drag = false
		_record("Zonenpunkt verschieben", _stroke_before)


## Closes the polygon being drawn into a new zone; false with fewer than three points.
func finish() -> bool:
	if draft.size() < 3:
		message.emit("Mindestens drei Punkte setzen")
		return false
	var pts := draft.duplicate()
	draft.clear()
	_commit("Zone zeichnen", func() -> void: map.zones.append(MapZones.make(kind, pts)))
	sel = map.zones.size() - 1
	message.emit("Zone %s angelegt" % MapZones.LABELS.get(kind, kind))
	changed.emit()
	return true


## Takes the last drawn point back; false if there is none.
func back() -> bool:
	if draft.is_empty():
		return false
	draft.resize(draft.size() - 1)
	changed.emit()
	return true


func cancel() -> void:
	draft.clear()
	_stroke = {}
	_drag = false
	changed.emit()


## One brush stamp at [param p]: merges a circle into the selected zone or starts a new one.
func stamp(p: Vector2) -> void:
	var circle := PackedVector2Array()
	for i: int in BRUSH_SIDES:
		circle.append(p + Vector2.from_angle(TAU * i / BRUSH_SIDES) * brush)
	if sel < 0:
		map.zones.append(MapZones.make(kind, circle))
		sel = map.zones.size() - 1
	else:
		var merged := outer(Geometry2D.merge_polygons(MapZones.polygon(map.zones[sel]), circle))
		if not merged.is_empty() and merged.size() <= MapZones.MAX_POINTS:
			map.zones[sel]["punkte"] = MapZones.points_out(merged)
	changed.emit()


## The largest outer polygon of a merge result (holes lie inside another result polygon).
static func outer(polys: Array[PackedVector2Array]) -> PackedVector2Array:
	var best := PackedVector2Array()
	var best_area := -1.0
	for poly: PackedVector2Array in polys:
		var hole := false
		for other: PackedVector2Array in polys:
			hole = hole or (other != poly and Geometry2D.is_point_in_polygon(poly[0], other))
		var a := area(poly)
		if not hole and a > best_area:
			best = poly
			best_area = a
	return best


static func area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i: int in poly.size():
		s += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(s) * 0.5


func _pick(p: Vector2) -> void:
	corner = -1
	if sel >= 0 and sel < map.zones.size():
		var poly := MapZones.polygon(map.zones[sel])
		for i: int in poly.size():
			if poly[i].distance_to(p) <= pick:
				corner = i
				_drag = true
				_stroke_before = MapState.capture(map)
				changed.emit()
				return
	sel = MapZones.index_at(map, p)
	message.emit("Zone gewählt" if sel >= 0 else "Keine Zone hier")
	changed.emit()


## Deletes the selected corner (at least three stay), otherwise the selected zone.
func delete() -> bool:
	if sel < 0 or sel >= map.zones.size():
		return false
	var pts: Array = map.zones[sel]["punkte"]
	if corner >= 0 and pts.size() > 3:
		var c := corner
		corner = -1
		var drop := func() -> void: (map.zones[sel]["punkte"] as Array).remove_at(c)
		return _commit("Zonenpunkt löschen", drop)
	var i := sel
	sel = -1
	corner = -1
	return _commit("Zone löschen", func() -> void: map.zones.remove_at(i))


## Sets field [param key] of the selected zone to [param value]; false without selection.
func set_field(key: String, value: Variant) -> bool:
	if sel < 0 or sel >= map.zones.size():
		return false
	var i := sel
	return _commit("Zone ändern", func() -> void: map.zones[i][key] = value)


## The selected zone; empty if none.
func selected() -> Dictionary:
	return map.zones[sel] if sel >= 0 and sel < map.zones.size() else {}


func _commit(label: String, op: Callable) -> bool:
	var before := MapState.capture(map)
	op.call()
	return _record(label, before)


func _record(label: String, before: Dictionary) -> bool:
	var after := MapState.capture(map)
	if after == before:
		return false
	if history != null:
		history.record(label, before, after)
	changed.emit()
	return true
