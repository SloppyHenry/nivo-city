class_name BuildCityMap
extends Node
## Keeps the city map of the preview up to date: after an edit the streets and houses of the
## maps ([CityMapData]) are read again when playing starts, not on every change.

## Marks that come from the running game; they stay as they are until the world loads again.
const KEPT: Array[StringName] = [&"saeule", &"taxi", &"laden", &"nacht", &"automat"]

var _stale := false


## Reads the map of [param m] again if it was edited since the last time.
static func refresh(m: BuildMode) -> void:
	var me := m.get_node_or_null(^"Stadtkarte") as BuildCityMap
	if me == null:
		me = BuildCityMap.new()
		me.name = "Stadtkarte"
		me._stale = m.history.can_undo() or m.history.can_redo()
		m.history.changed.connect(func() -> void: me._stale = true)
		m.add_child(me)
	var minimap := m.get_parent().get_node_or_null(^"Hud/Minimap") as Minimap
	if not me._stale or minimap == null or m.roads.editor.plan == null:
		return
	me._stale = false
	minimap.set_city(renewed(minimap.city, m.roads.editor.plan, m.houses.cells.city(), m.map))


## The map of [param plan] with the marks of [param old] that the plan does not know.
static func renewed(
	old: CityMapData, plan: StreetPlanData, city: CityBuildings, map: MapData
) -> CityMapData:
	var houses: Array[GlbPlacement] = []
	var trees: Array[GlbPlacement] = []
	if city != null:
		houses = city.placements
		trees = city.placements + city.kit
	var out := CityMapData.of(plan, houses, trees, map)
	if old != null:
		out.drop_empty_berths(map, old.solids)
		out.add_places(old.places.filter(func(p: Dictionary) -> bool: return p["kind"] in KEPT))
	return out
