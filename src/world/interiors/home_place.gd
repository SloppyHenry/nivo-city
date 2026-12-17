class_name HomePlace
extends RefCounted
## Where the own apartment opens: at its real door in the hallway of its building, turned
## like the unit, so the windows look onto the real street (the building's shell is hidden
## meanwhile). Without a known door (started at home) it opens below the map as before.


## {xf: Transform3D, site: int (building whose shell is hidden, -1 none)}.
static func of(
	streamer: InteriorStreamer, back: Dictionary, house_id: String, model_key: String, at: Vector3
) -> Dictionary:
	var below := Transform3D(Basis(), Vector3(at.x, InteriorStreamer.INSTANCE_Y, at.z))
	var site := int(back.get("site", -1))
	var r := streamer.room_of(site) if site >= 0 else null
	var d := HomeDoors.door_of(r, house_id) if r != null else {}
	var entry := streamer.loader.catalog.entry(model_key)
	if d.is_empty() or entry.is_empty():
		return {"xf": below, "site": -1}
	var door: Dictionary = (entry["tueren"] as Array)[0]
	var world := r.to_global((d["pos"] as Vector3) + Vector3(0, r.floor_y(int(d["stock"])), 0))
	var rein := (r.global_basis * (d["rein"] as Vector3)).normalized()
	var inward := -(door["richtung"] as Vector3)
	var yaw := atan2(rein.x, rein.z) - atan2(inward.x, inward.z)
	var basis := Basis(Vector3.UP, yaw)
	var xf := Transform3D(basis, world - basis * ((door["pos"] as Vector3) + Vector3(0, 0.3, 0)))
	return {"xf": xf, "site": site}


## Point in front of the door of [param site] (way back without a known elevator).
static func entrance_door(streamer: InteriorStreamer, site: int, from: Vector3) -> Vector3:
	return from if site < 0 else streamer.door_world(site) + streamer.door_outward(site) * 2.0


## Site index of the apartment entrance nearest to [param from], -1 if none.
static func nearest_entrance(home: InteriorHome, streamer: InteriorStreamer, from: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i: int in streamer.site_count():
		if not home.is_entrance(streamer.site_key(i)):
			continue
		var door := streamer.door_world(i)
		var d := Vector2(door.x - from.x, door.z - from.z).length()
		if d < best_d:
			best = i
			best_d = d
	return best
