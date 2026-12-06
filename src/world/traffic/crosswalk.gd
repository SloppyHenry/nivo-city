class_name Crosswalk
extends RefCounted
## A pedestrian crossing: area and who is on it right now.
##
## The crossing knows no traffic light logic; it only tracks the people
## currently on its area.

## Running id of the crossing.
var id: int = 0
## Area of the crossing in the xz plane.
var area: Rect2 = Rect2()
## [enum TrafficPhaseModel.Axis] of the crossed street.
var road_axis: int = 0
## Index of the junction it belongs to.
var intersection: int = 0
## Who is on it right now (key: int id of the pedestrian).
var _occupants: Dictionary = {}


## Crossing with id, area, axis and junction.
func _init(
	p_id: int = 0, p_area: Rect2 = Rect2(), p_axis: int = 0, p_intersection: int = 0
) -> void:
	id = p_id
	area = p_area
	road_axis = p_axis
	intersection = p_intersection


## A pedestrian signal enters the crossing.
func enter(walker_id: int) -> void:
	_occupants[walker_id] = true


## A pedestrian signal leaves the crossing again.
func leave(walker_id: int) -> void:
	_occupants.erase(walker_id)


## Is the crossing occupied?
func is_occupied() -> bool:
	return not _occupants.is_empty()


## Number of people on the crossing.
func occupant_count() -> int:
	return _occupants.size()


## Is the point (xz) on the crossing area?
func contains(point: Vector2) -> bool:
	return area.has_point(point)
