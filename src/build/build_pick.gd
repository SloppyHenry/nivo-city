class_name BuildPick
extends RefCounted
## "Select" tool: a click on a house or a street opens the matching tool and selects
## the element in the bar below (house model, street type).

## Distance (m) within which a click still hits a street.
const STREET_RADIUS := 6.0


## Left click with the select tool; true if something was picked.
static func try(
	event: InputEvent,
	dock: BuildDock,
	pointer: BuildPointer,
	houses: BuildHouses,
	roads: BuildRoads
) -> bool:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return false
	if dock.current_tool() != &"select" or pointer.last_hit == null:
		return false
	var pos: Vector2 = pointer.last_hit
	var house := houses.cells.house_at(pos)
	if house != null:
		_choose(dock, &"house")
		houses.bar.select_key(house.group + "/" + house.model)
		return true
	var hit := RoadEdit.nearest_segment(roads.editor.map, pos, STREET_RADIUS)
	if hit.is_empty():
		return false
	_choose(dock, &"street")
	roads.bar.select_mode(RoadTool.Mode.REBUILD)
	roads.bar.select_class(str((hit["seg"] as Dictionary)["class"]))
	return true


static func _choose(dock: BuildDock, id: StringName) -> void:
	dock.set_tool(id)
	dock.tool_selected.emit(id)
