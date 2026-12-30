class_name PlaceTool
extends RefCounted
## Special places tool logic on the map data (no scene, testable): a click sets a point mark
## of [member kind]; area kinds (parking lot, no-go area) are drawn as a polygon like zones
## (Enter or a click on the first point closes it). A click on an existing mark selects it;
## the selection can be renamed, turned (parking direction) or deleted. One undo step each.

signal changed
signal message(text: String)

var map: MapData
var history: BuildHistory
var kind := "mission"
var pick := 4.0
var sel := -1
var draft := PackedVector2Array()
## Boat berth next to a point as (x, z, yaw), Vector3.INF without enough water.
var berth_at: Callable = Callable()


func press(p: Vector2) -> void:
	if draft.is_empty():
		var hit := MapPlaces.index_near(map, p, pick)
		if hit >= 0:
			sel = hit
			message.emit("%s gewählt" % MapPlaces.LABELS.get(str(map.places[hit]["art"]), ""))
			changed.emit()
			return
	if MapPlaces.is_area(kind):
		if draft.size() >= 3 and p.distance_to(draft[0]) <= pick:
			finish()
		else:
			draft.append(p)
			changed.emit()
		return
	var entry := MapPlaces.point(kind, p)
	if kind == MapPlaces.BERTH:
		var pose: Vector3 = berth_at.call(p) if berth_at.is_valid() else Vector3.INF
		if pose == Vector3.INF:
			message.emit("Hier ist kein Platz für ein Boot: tieferes Wasser am Ufer wählen")
			return
		entry = BoatBerths.mark(pose)
	if _commit("Ort setzen", func() -> void: map.places.append(entry)):
		sel = map.places.size() - 1
		message.emit("%s gesetzt" % MapPlaces.LABELS.get(kind, kind))
		changed.emit()


## Closes the area being drawn; false with fewer than three points.
func finish() -> bool:
	if draft.size() < 3:
		message.emit("Mindestens drei Punkte setzen")
		return false
	var entry := MapPlaces.area(kind, draft.duplicate())
	draft.clear()
	_commit("Fläche setzen", func() -> void: map.places.append(entry))
	sel = map.places.size() - 1
	message.emit("%s angelegt" % MapPlaces.LABELS.get(kind, kind))
	changed.emit()
	return true


func back() -> bool:
	if draft.is_empty():
		return false
	draft.resize(draft.size() - 1)
	changed.emit()
	return true


func cancel() -> void:
	draft.clear()
	changed.emit()


func selected() -> Dictionary:
	return map.places[sel] if sel >= 0 and sel < map.places.size() else {}


func delete() -> bool:
	if selected().is_empty():
		return false
	var i := sel
	sel = -1
	return _commit("Ort löschen", func() -> void: map.places.remove_at(i))


func set_field(key: String, value: Variant) -> bool:
	if selected().is_empty():
		return false
	var i := sel
	return _commit("Ort ändern", func() -> void: map.places[i][key] = value)


func _commit(label: String, op: Callable) -> bool:
	var before := MapState.capture(map)
	op.call()
	var after := MapState.capture(map)
	if after == before:
		return false
	if history != null:
		history.record(label, before, after)
	changed.emit()
	return true
