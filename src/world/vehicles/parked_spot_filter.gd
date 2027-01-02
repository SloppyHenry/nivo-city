class_name ParkedSpotFilter
extends RefCounted
## What parked cars keep off: lamps, trees, benches and other furniture, signal poles,
## doorways, the stairs of the subway and houses. [method apply] runs on the server and every
## client, so the spots (and the tow service's free spot) are the same everywhere.

## Half width and half length of a car (m).
const HALF := Vector2(0.95, 2.3)
## Steps of a house are looked for this far apart (m) below a car.
const SAMPLE := 0.3


## The kerb spots of [param net] keep off everything in [param life]; a car beside the kerb
## ([OwnCarDesk]) keeps off [member MobilNet.kept_free].
static func apply(net: MobilNet, life: CityLife) -> void:
	var blocked := points(life)
	net.set_kerb_blocked(blocked)
	net.kept_free = life.door_zones().outlines() + GroundOpenings.outlines()
	if life.walls == null:
		return
	var inside := PackedVector2Array()
	for c: Dictionary in net.kerb_spots(OwnCarRules.PARK_SEED):
		var at := Vector2(float(c["x"]), float(c["z"]))
		if life.walls.overlaps(outline(at, float(c["yaw"]))):
			inside.append(at)
	if not inside.is_empty():
		blocked.append_array(inside)
		net.set_kerb_blocked(blocked)


## Ground a car at [param at] facing [param yaw] covers (xz).
static func outline(at: Vector2, yaw: float) -> PackedVector2Array:
	var f := Vector2(sin(yaw), cos(yaw)) * HALF.y
	var r := Vector2(cos(yaw), -sin(yaw)) * HALF.x
	return PackedVector2Array([at + f + r, at + f - r, at - f - r, at - f + r])


## Does a car at [param at] facing [param yaw] stand in a house or on the steps at its door?
static func in_house(walls: FootprintGrid, at: Vector2, yaw: float) -> bool:
	var car := outline(at, yaw)
	if walls.overlaps(car):
		return true
	var along := ceili(HALF.y * 2.0 / SAMPLE)
	var across := ceili(HALF.x * 2.0 / SAMPLE)
	for i: int in along + 1:
		var from := car[0].lerp(car[3], float(i) / along)
		var to := car[1].lerp(car[2], float(i) / along)
		for k: int in across + 1:
			var p := from.lerp(to, float(k) / across)
			if not is_nan(DoorSteps.height_at(p.x, p.y, INF)):
				return true
	return false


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
