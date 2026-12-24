class_name BoatBerths
extends RefCounted
## Berths of a map (`orte`, kind [constant MapPlaces.BERTH]) as boat poses (x, z, yaw).
## A berth without room for the hull (dry, too shallow, something in the way) stays empty.


## Poses of all usable berths of [param map] in map order; the index is the boat's number.
static func of(map: MapData, solids: RefCounted) -> PackedVector3Array:
	var probe := BoatPhysics.new()
	probe.use_world(solids)
	var out := PackedVector3Array()
	for place: Dictionary in MapPlaces.of_kind(map, MapPlaces.BERTH):
		var at := MapPlaces.spot(place)
		var yaw := deg_to_rad(float(place.get("richtung", 0.0)))
		if probe.fits(at, yaw, out):
			out.append(Vector3(at.x, at.y, yaw))
	return out


## A berth mark for the map at [param pose] (x, z, yaw).
static func mark(pose: Vector3, name: String = "") -> Dictionary:
	var d := MapPlaces.point(MapPlaces.BERTH, Vector2(pose.x, pose.y), name)
	d["richtung"] = snappedf(fposmod(rad_to_deg(pose.z), 360.0), 0.1)
	return d
