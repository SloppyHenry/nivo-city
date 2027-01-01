class_name DemolishTargets
extends RefCounted
## What the demolish tool ([BuildDemolish]) can remove at a ground point. [method find] returns
## {"sort", "text", "drag", "draw", "take"}: label, whether dragging takes more of it, how to
## highlight it and how to remove it. Removal goes through the owners of the data, so undo,
## scene and map stay in step.

## A single plant or piece of furniture is hit within this distance in m.
const PLANT_REACH := 2.5
## Rivers, lakes and structures are hit this far beyond their edge in m.
const WATER_REACH := 3.0
## Tunnels are hit this far beside their middle in m.
const METRO_REACH := 6.0

var streets := RoadDemolish.new()
## Circle of the plant brush in m.
var radius := 12.0

var _m: BuildMode


func setup(m: BuildMode) -> void:
	_m = m
	streets.editor = m.roads.editor


## Target of sort [param finder] at [param p]; empty if there is none.
func find(finder: StringName, p: Vector2) -> Dictionary:
	var t: Dictionary = call("_" + finder, p)
	if not t.is_empty():
		t["sort"] = finder
	return t


## Pick distance for marks: grows with the camera height.
func _pick() -> float:
	return clampf(_m.cam.height * 0.02, 3.0, 40.0)


func _entry(text: String, drag: bool, draw: Callable, take: Callable) -> Dictionary:
	return {"text": text, "drag": drag, "draw": draw, "take": take}


func _ring(p: Vector2, r: float) -> Callable:
	return _m.houses.preview.show_circle.bind(p, r, false)


func _house(p: Vector2) -> Dictionary:
	var h := _m.houses.cells.house_at(p)
	if h == null:
		return {}
	var poly: Array[PackedVector2Array] = [h.footprint]
	var draw := _m.houses.preview.show_polys.bind(poly, false)
	return _entry("Haus entfernen", true, draw, _m.houses.actions.remove.bind(h))


func _block(p: Vector2) -> Dictionary:
	var b := _m.houses.blocks.block_at(p)
	if b == null:
		return {}
	var draw := _m.houses.preview.show_outline.bind(b.polygon)
	return _entry("Block leeren", false, draw, _m.houses.actions.clear_block.bind(b))


func _street(p: Vector2) -> Dictionary:
	var s := streets.hit(p)
	if s.is_empty():
		return {}
	var draw := func() -> void:
		_m.houses.preview.show_street(streets.path(s), 2.0 * float(s["half"]))
	return _entry("Straße abreißen", false, draw, streets.remove_at.bind(p))


## The nearest single plant or piece of furniture; null if none is in reach.
func plant_at(p: Vector2) -> GlbPlacement:
	var best: GlbPlacement = null
	var best_d := PLANT_REACH
	for g: GlbPlacement in _m.houses.cells.kit_near(p, PLANT_REACH):
		var d := Vector2(g.transform.origin.x, g.transform.origin.z).distance_to(p)
		if g.area_name == "GREENERY" and d <= best_d:
			best = g
			best_d = d
	return best


func _plant(p: Vector2) -> Dictionary:
	var best := plant_at(p)
	if best == null:
		return {}
	var at := Vector2(best.transform.origin.x, best.transform.origin.z)
	var text := "%s entfernen" % GreeneryCatalog.label_of(best.group + "/" + best.model)
	var take := _m.houses.actions.erase_green.bind(at, 0.05)
	return _entry(text, true, _ring(at, 1.5), take)


## All plants in the brush circle (the circle shows even where nothing grows).
func _plants(p: Vector2) -> Dictionary:
	var take := _m.houses.actions.erase_green.bind(p, radius)
	return _entry("Grün entfernen", true, _ring(p, radius), take)


func _water(p: Vector2) -> Dictionary:
	var water := _m.input_handler.water
	var hit := water.field().waters.find_near(water.field(), p, WATER_REACH)
	if hit.is_empty():
		return {}
	var text := "%s entfernen" % str(hit["name"])
	return _entry(text, false, _ring(p, 6.0), water.remove_at.bind(p, WATER_REACH))


## Station or track of the subway below [param p].
func _metro(p: Vector2) -> Dictionary:
	var tool := _m.input_handler.metro
	if not tool.session.is_ready():
		return {}
	var hit := tool.pick(p, METRO_REACH)
	if hit.is_empty():
		return {}
	var is_hall := int(hit[0]) == MetroHand.STATION
	var text := "Strecke entfernen"
	if is_hall:
		text = "Bahnhof %s entfernen" % tool.session.hall(int(hit[1])).get("name", "")
	else:
		hit[0] = MetroHand.TRACK
	return _entry(text, false, _ring(p, 8.0), tool.remove.bind(hit))


func _stop(p: Vector2) -> Dictionary:
	var tool := _m.b6.stop_tool
	var i := tool.marked_near(p)
	if i < 0:
		return {}
	var name := str(StopTool.NAMES.get(str(_m.map.stops[i].get("art", "")), "Haltepunkt"))
	return _entry("%s entfernen" % name, false, _ring(p, 5.0), tool.remove.bind(i))


func _start(p: Vector2) -> Dictionary:
	var i := MapStarts.index_near(_m.map, p, _pick())
	if i < 0:
		return {}
	var take := func() -> void:
		_m.b6.areas.starts.sel = i
		_m.b6.areas.starts.delete()
	return _entry("Start entfernen", false, _ring(p, 5.0), take)


## A point mark (areas count through [method _outline] or, in "Marken", [method _zone]).
func _place(p: Vector2) -> Dictionary:
	var i := MapPlaces.index_near(_m.map, p, _pick())
	if i < 0 or _m.map.places[i].has("punkte"):
		return {}
	return _place_entry(i, _ring(p, 5.0))


func _place_entry(i: int, draw: Callable) -> Dictionary:
	var name := str(MapPlaces.LABELS.get(str(_m.map.places[i]["art"]), "Ort"))
	var take := func() -> void:
		_m.b6.areas.places.sel = i
		_m.b6.areas.places.delete()
	return _entry("%s entfernen" % name, false, draw, take)


## Zone or area mark whose border is under the pointer (inside them houses come first).
func _outline(p: Vector2) -> Dictionary:
	return _area(p, false)


## Zone or area mark under the pointer.
func _zone(p: Vector2) -> Dictionary:
	return _area(p, true)


func _area(p: Vector2, inside: bool) -> Dictionary:
	var reach := _pick()
	for i: int in _m.map.places.size():
		var place: Dictionary = _m.map.places[i]
		if place.has("punkte") and _hits(MapZones.polygon(place), p, reach, inside):
			return _place_entry(i, _draw_area(MapZones.polygon(place)))
	for i: int in _m.map.zones.size():
		var poly := MapZones.polygon(_m.map.zones[i])
		if not _hits(poly, p, reach, inside):
			continue
		var take := func() -> void:
			_m.b6.areas.zones.corner = -1
			_m.b6.areas.zones.sel = i
			_m.b6.areas.zones.delete()
		return _entry("Zone entfernen", false, _draw_area(poly), take)
	return {}


func _draw_area(poly: PackedVector2Array) -> Callable:
	return _m.houses.preview.show_outline.bind(poly)


static func _hits(poly: PackedVector2Array, p: Vector2, reach: float, inside: bool) -> bool:
	if inside and Geometry2D.is_point_in_polygon(p, poly):
		return true
	for i: int in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		if q.distance_to(p) <= reach:
			return true
	return false
