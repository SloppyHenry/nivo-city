class_name MetroNames
extends RefCounted
## Suggests the name of a new station: the nearest named place, else the street above it, else
## the district; never one that is taken.

const PLACE_REACH := 120.0
const STREET_REACH := 14.0


static func suggest(map: MapData, p: Vector2, taken: Array[String]) -> String:
	for name: String in [_place(map, p), _street(map, p), MapZones.district_at(map, p)]:
		if name.is_empty():
			continue
		if not taken.has(name):
			return name
		for i: int in range(2, 100):
			if not taken.has("%s %d" % [name, i]):
				return "%s %d" % [name, i]
	return ""


static func _place(map: MapData, p: Vector2) -> String:
	var best := ""
	var best_d := PLACE_REACH
	for d: Dictionary in map.places + map.plazas:
		var name := str(d.get("name", "")).strip_edges()
		var gap := MapPlaces.spot(d).distance_to(p)
		if not name.is_empty() and gap < best_d and str(d.get("art", "")) != MapPlaces.BLOCKED:
			best = name
			best_d = gap
	return best


static func _street(map: MapData, p: Vector2) -> String:
	var hit := RoadEdit.nearest_segment(map, p, STREET_REACH)
	if hit.is_empty():
		return ""
	var seg: Dictionary = hit["seg"]
	return StreetNames.display(str(seg.get("name", "")), str(seg.get("name_en", "")))
