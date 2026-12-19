class_name StartsTool
extends RefCounted
## Several player starts (logic on the map data, testable): a click on a start marker selects
## it; with [member add_mode] a click near a street adds a further start (on foot anywhere).
## The selection can become the main start, switch mode, turn its view and be renamed or
## deleted. Setting the main start itself stays with [PlayerStartTool].

signal changed
signal message(text: String)

const MAX_DIST := 40.0
const TURN := 45.0

var map: MapData
var history: BuildHistory
var add_mode := false
## Mode of new starts: `auto` or `fuss`.
var mode := "auto"
var pick := 4.0
## Selected start, index in [method MapStarts.all]; -1 none.
var sel := -1


## Click at ground point [param p]; true if it was used here (else the main start tool acts).
func press(p: Vector2) -> bool:
	var hit := MapStarts.index_near(map, p, pick)
	if hit >= 0:
		sel = hit
		message.emit("Hauptstart gewählt" if hit == 0 else "Start %d gewählt" % (hit + 1))
		changed.emit()
		return true
	if not add_mode:
		sel = -1
		return false
	var spot := _spot(p)
	if spot.is_empty():
		message.emit("Start nur auf Straßen (oder zu Fuß)")
		return true
	var entry := MapStarts.entry(spot["pos"] as Vector2, float(spot["rot"]), mode)
	var added := [false]  # lambdas capture by value
	_commit("Weiteren Start setzen", func() -> void: added[0] = MapStarts.add(map, entry))
	if not bool(added[0]):
		message.emit("Höchstens %d Starts" % MapStarts.MAX_STARTS)
		return true
	sel = MapStarts.all(map).size() - 1
	message.emit("Start %d gesetzt" % (sel + 1))
	return true


func _spot(p: Vector2) -> Dictionary:
	var s := MapGeometry.nearest_street(map, p, true)
	if not s.is_empty() and (s["pos"] as Vector2).distance_to(p) <= MAX_DIST:
		var dir: Vector2 = s["dir"]
		return {"pos": s["pos"], "rot": rad_to_deg(atan2(dir.x, dir.y))}
	return {"pos": p, "rot": 0.0} if mode == "fuss" else {}


func selected() -> Dictionary:
	var all := MapStarts.all(map)
	return all[sel] if sel >= 0 and sel < all.size() else {}


func make_main() -> bool:
	if sel <= 0:
		return false
	var i := sel
	sel = 0
	return _commit("Hauptstart wählen", func() -> void: MapStarts.make_main(map, i))


## Changes the selected start: [param key] in `modus`, `name`, `rot`.
func set_field(key: String, value: Variant) -> bool:
	var s := selected()
	if s.is_empty():
		return false
	s[key] = value
	var i := sel
	return _commit("Start ändern", func() -> void: MapStarts.set_at(map, i, s))


func toggle_mode() -> bool:
	var s := selected()
	return not s.is_empty() and set_field("modus", "fuss" if s["modus"] == "auto" else "auto")


func turn(deg: float = TURN) -> bool:
	var s := selected()
	return not s.is_empty() and set_field("rot", fposmod(float(s["rot"]) + deg, 360.0))


func delete() -> bool:
	if selected().is_empty() or MapStarts.all(map).size() < 2:
		message.emit("Der letzte Start bleibt")
		return false
	var i := sel
	sel = -1
	return _commit("Start löschen", func() -> void: MapStarts.remove(map, i))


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
