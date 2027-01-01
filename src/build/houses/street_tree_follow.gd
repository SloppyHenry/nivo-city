class_name StreetTreeFollow
extends RefCounted
## Street trees follow the streets in the map editor: planned anew in the background like for a
## fresh map ([method CityPlan.plan_fresh]); only those that differ come and go.

## Trees this close (m) are the same one.
const NEAR := 0.05
const STEP_US := 4000

var cells: HouseCells
var _map: MapData
var _doors: DoorClearance
var _fresh: Array[GlbPlacement] = []
var _gone: Array[GlbPlacement] = []


func _init(map: MapData, house_cells: HouseCells) -> void:
	_map = map
	cells = house_cells


## Adds the steps for the streets [param graph] to [param steps]; [param field]: terrain of the
## map, null for a flat one.
func add_to(steps: StepQueue, graph: StreetGraph, plan: StreetPlanData, field: HeightField) -> void:
	steps.add(func() -> void: _doors = DoorClearance.build(cells.city().placements))
	var found: Array[GlbPlacement] = []
	steps.add_background(func() -> void: found.assign(_planned(graph, plan, field)))
	steps.add(func() -> void: _compare(found))
	steps.add_while(_change)
	steps.add_while(cells.flush_next)


func _planned(graph: StreetGraph, plan: StreetPlanData, field: HeightField) -> Array[GlbPlacement]:
	var cover := StreetCover.build(graph, plan)
	var out := StreetTreePlanner.plan(graph, _doors, cover, StoredHeights.of(plan))
	out = MapPlaces.out_of(out, MapPlaces.blocked_areas(_map))
	return Forecourts.keep_off(WaterDry.drop_wet(out, field), cells.city().placements)


func _compare(found: Array[GlbPlacement]) -> void:
	var old: Array[GlbPlacement] = cells.city().kit.filter(
		func(p: GlbPlacement) -> bool: return p.area_name == StreetTreePlanner.AREA
	)
	_gone = without(old, found)
	_fresh = without(found, old)
	var hider := cells.hider
	for p: GlbPlacement in old:  # what made way for a street is planned away or stands again
		if hider != null and hider.is_hidden(p):
			hider.show(p)


## The trees of [param list] that do not stand in [param other].
static func without(list: Array[GlbPlacement], other: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var there := {}
	for p: GlbPlacement in other:
		there.get_or_add(_cell(p), []).append(p)
	return list.filter(
		func(p: GlbPlacement) -> bool:
			var c := _cell(p)
			for k: int in 9:
				for q: GlbPlacement in there.get(c + Vector2i(k % 3 - 1, k / 3 - 1), []):
					if _same(p, q):
						return false
			return true
	)


static func _cell(p: GlbPlacement) -> Vector2i:
	return Vector2i(roundi(p.transform.origin.x), roundi(p.transform.origin.z))


## The height counts only on streets with stored heights, the terrain sets the others.
static func _same(a: GlbPlacement, b: GlbPlacement) -> bool:
	if a.model != b.model or a.group != b.group or a.on_profile != b.on_profile:
		return false
	var off := a.transform.origin - b.transform.origin
	if not a.on_profile:
		off.y = 0.0
	return off.length() < NEAR


## Takes away and plants for [constant STEP_US]; true while something is left.
func _change() -> bool:
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < STEP_US:
		if not _gone.is_empty():
			cells.remove_kit(_gone.pop_back())
		elif not _fresh.is_empty():
			cells.add_kit(_fresh.pop_back())
		else:
			return false
	return true
