class_name ParkedSpotFilter
extends RefCounted
## What parked cars keep off: lamps, trees, benches and other furniture, signal poles,
## doorways and the stairs of the subway. Handed to [method MobilNet.set_kerb_blocked] on the server and every
## client, so the spots (and the tow service's free spot) are the same everywhere.


## Blocked points (xz) of [param life].
static func points(life: CityLife) -> PackedVector2Array:
	var out := life.posts.duplicate()
	for f: StreetFurniturePlanner.FurnitureSpec in life.furniture_plan:
		out.append(Vector2(f.position.x, f.position.z))
	if life.traffic_layout != null:
		for p: Vector3 in life.traffic_layout.vehicle_positions + life.traffic_layout.ped_positions:
			out.append(Vector2(p.x, p.z))
	out.append_array(life.door_zones().sample_points())
	out.append_array(GroundOpenings.sample_points())
	return out
