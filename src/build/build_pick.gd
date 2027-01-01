class_name BuildPick
extends RefCounted
## "Select" tool: a click on a house, a street, a plant or water ([BuildPickNature]) opens its
## properties on the right.
## "Bearbeiten" there opens the matching tool with the element chosen (house model,
## street type in "Umbauen").

## Distance (m) within which a click still hits a street.
const STREET_RADIUS := 6.0
const KINDS: Dictionary[String, String] = {
	HouseKind.HOME: "Wohnhaus", HouseKind.SPECIAL: "Sonderbau"
}


## Left click with the select tool; true if something was picked.
static func try(event: InputEvent, m: BuildMode) -> bool:
	var dock := m.dock
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return false
	if dock.current_tool() != &"select" or m.pointer.last_hit == null:
		return false
	var pos: Vector2 = m.pointer.last_hit
	var house := m.houses.cells.house_at(pos)
	if house != null:
		_open_house(dock, m.houses, house)
		return true
	if BuildPickNature.open(m, pos):
		if dock.shop != null:
			dock.shop.shut()
		return true
	var hit := RoadEdit.nearest_segment(m.roads.editor.map, pos, STREET_RADIUS)
	if hit.is_empty():
		dock.props.close()
		if dock.shop != null:
			dock.shop.shut()
		return false
	_open_street(dock, m.roads, hit["seg"] as Dictionary)
	return true


static func _open_house(dock: BuildDock, houses: BuildHouses, house: GlbPlacement) -> void:
	var key := house.group + "/" + house.model
	if dock.shop != null and HouseKind.is_shop(HouseKind.stem(key)):
		dock.props.close()
		dock.shop.open_house(houses.actions, house)
		return
	if dock.shop != null:
		dock.shop.shut()
	var kind: String = KINDS.get(HouseKind.of(key), "")
	var rows := [
		["Art", kind if not kind.is_empty() else BuildingCatalog.area_label(house.group)],
		["Gebiet", BuildingCatalog.area_label(house.area_name)],
		["Grundfläche", "%d m²" % roundi(absf(_area(house.footprint)))],
	]
	dock.props.open(
		BuildingCatalog.label_of(key), rows, [["Bearbeiten", _edit_house.bind(dock, houses, key)]]
	)


static func _open_street(dock: BuildDock, roads: BuildRoads, seg: Dictionary) -> void:
	if dock.shop != null:
		dock.shop.shut()
	var cls := str(seg["class"])
	var line := MapGeometry.polyline(seg, MapGeometry.node_index(roads.editor.map))
	var length := 0.0
	for i: int in line.size() - 1:
		length += line[i].distance_to(line[i + 1])
	var reopen := func(s: Dictionary) -> void: _open_street(dock, roads, s)
	dock.props.open(
		"Straße",
		(
			[["Typ", _road_name(cls)], ["Länge", "%d m" % roundi(length)]]
			+ StreetTunnelProps.rows(roads, seg)
		),
		(
			[["Bearbeiten", _edit_street.bind(dock, roads, cls)]]
			+ StreetTunnelProps.actions(roads, seg, reopen)
		)
	)


static func _edit_house(dock: BuildDock, houses: BuildHouses, key: String) -> void:
	dock.take_tool(&"house")
	houses.bar.select_key(key)
	dock.context.mark(key)


static func _edit_street(dock: BuildDock, roads: BuildRoads, cls: String) -> void:
	dock.take_tool(&"street")
	roads.bar.select_mode(RoadTool.Mode.REBUILD)
	roads.bar.select_class(cls)


static func _road_name(cls: String) -> String:
	for t: Array in RoadRules.TYPES:
		if str(t[0]) == cls:
			return str(t[1])
	return cls


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i: int in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5
