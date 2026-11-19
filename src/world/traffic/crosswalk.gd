class_name Crosswalk
extends RefCounted
## Ein Fußgängerüberweg: Fläche und wer gerade darauf ist.
##
## Der Überweg kennt keine Ampellogik; er verwaltet nur die Personen, die sich
## aktuell auf seiner Fläche befinden.

## Fortlaufende Kennnummer des Überwegs.
var id: int = 0
## Fläche des Überwegs in der xz-Ebene.
var area: Rect2 = Rect2()
## [enum TrafficPhaseModel.Axis] der gequerten Straße.
var road_axis: int = 0
## Index der zugehörigen Kreuzung.
var intersection: int = 0
## Wer gerade darauf ist (Schlüssel: int-ID des Fußgängers).
var _occupants: Dictionary = {}


## Überweg mit Kennung, Fläche, Achse und Kreuzung.
func _init(
	p_id: int = 0, p_area: Rect2 = Rect2(), p_axis: int = 0, p_intersection: int = 0
) -> void:
	id = p_id
	area = p_area
	road_axis = p_axis
	intersection = p_intersection


## Ein Fußgängersignal betritt den Überweg.
func enter(walker_id: int) -> void:
	_occupants[walker_id] = true


## Ein Fußgängersignal verlässt den Überweg wieder.
func leave(walker_id: int) -> void:
	_occupants.erase(walker_id)


## Ist der Überweg belegt?
func is_occupied() -> bool:
	return not _occupants.is_empty()


## Anzahl der Personen auf dem Überweg.
func occupant_count() -> int:
	return _occupants.size()


## Liegt der Punkt (xz) auf der Überwegsfläche?
func contains(point: Vector2) -> bool:
	return area.has_point(point)
