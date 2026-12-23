class_name FriesStand
extends RefCounted
## Where the fries stand stands: at the shop mark (`orte`, kind `laden`) named
## [constant NAME] of the map, moved to the nearest place clear of houses, streets and water.
## A map without the mark (a new, empty one) has no stand.

const KIND := "laden"
const NAME := "Pommesbude"
## Footprint with room for the bar stools and guests at the counter (local -Z).
const RECT := Rect2(-2.6, -4.0, 5.2, 6.4)
## So far from the mark the stand may move (m).
const REACH := 15.0
## Sidewalk around a square (m).
const RIM := 4.0


## {"pos": Vector2, "yaw": float}; empty without a mark or without room.
static func spot(map: MapData, graph: StreetGraph, houses: Array[PackedVector2Array]) -> Dictionary:
	if not ClassDB.class_exists(BuildingSnap.NATIVE):
		return {}
	var bands := _squares(map)
	if graph != null:
		bands.append_array(BuildingSnap.pack(BuildingSnap.bands_of(graph)))
	for place: Dictionary in MapPlaces.of_kind(map, KIND):
		if str(place.get("name", "")) != NAME:
			continue
		var at := MapPlaces.spot(place)
		var yaw := _yaw(map, at)
		var free: PackedVector2Array = ClassDB.class_call_static(
			BuildingSnap.NATIVE, &"free_spot", at, rad_to_deg(yaw), RECT, bands, houses, REACH
		)
		if not free.is_empty() and not WaterQuery.at(free[0]).wet():
			return {"pos": free[0], "yaw": yaw}
	return {}


## The squares as bands (a, b, half width): cars drive round them.
static func _squares(map: MapData) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p: Dictionary in map.plazas:
		var at := Vector2(float(p["x"]), float(p["z"]))
		var long := maxf(float(p.get("rx", 0.0)), float(p.get("radius", 0.0)))
		var half := maxf(float(p.get("ry", 0.0)), float(p.get("radius", 0.0)))
		var way := Vector2.from_angle(deg_to_rad(float(p.get("angle_deg", 0.0))))
		way *= maxf(long - half, 0.1)
		out.append_array([at.x - way.x, at.y - way.y, at.x + way.x, at.y + way.y, half + RIM])
	return out


## The counter faces the nearest street.
static func _yaw(map: MapData, at: Vector2) -> float:
	var street := MapGeometry.nearest_street(map, at)
	if street.is_empty():
		return 0.0
	var to: Vector2 = at - (street["pos"] as Vector2)
	return atan2(to.x, to.y)
