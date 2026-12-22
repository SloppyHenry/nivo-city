class_name HomePlace
extends RefCounted
## Where the own apartment belongs in the city. The apartment itself opens below the map (it is
## larger than its unit); its real place decides what the windows show ([HomeWindow]) and
## where its door leads: into the hallway, or to the street in a house without hallways.

const EYE := 1.6
## The window camera stands this far in front of the facade (m).
const OFF_FACADE := 0.4
## Who leaves the apartment stands this far in front of its door (m).
const OFF_DOOR := 0.7


## The apartment's own spot below the map, at the xz of [param at].
static func below(at: Vector3) -> Transform3D:
	return Transform3D(Basis(), Vector3(at.x, InteriorStreamer.INSTANCE_Y, at.z))


## View out of the windows of the apartment of [param house_id] in [param site] (global, along
## -z): in front of the facade on the side of its unit, at the height of its floor;
## [param top]: on the top floor. Without hallways above the street door.
static func view(
	streamer: InteriorStreamer, site: int, house_id: String, at: Vector3, top := false
) -> Transform3D:
	if site < 0:
		return Transform3D(Basis(), at + Vector3.UP * EYE)
	var r := streamer.room_of(site)
	var out := streamer.door_outward(site)
	var eye := streamer.door_world(site) + out * OFF_FACADE
	var d := HomeDoors.door_of(r, house_id)
	if top and r != null:
		eye.y = r.to_global(Vector3(0, r.floor_y(r.floors() - 1), 0)).y
	elif not d.is_empty():
		var rein: Vector3 = d["rein"]
		var pos: Vector3 = d["pos"]
		pos += rein * (reach(r.model.bounds, pos, rein) + OFF_FACADE)
		eye = r.to_global(pos + Vector3(0, r.floor_y(int(d["stock"])), 0))
		out = (r.global_basis * rein).normalized()
	return Transform3D(Basis.looking_at(out, Vector3.UP), eye + Vector3.UP * EYE)


## How far one can go from [param from] along [param dir] (xz axis) inside the box [param b].
static func reach(b: AABB, from: Vector3, dir: Vector3) -> float:
	var t := INF
	for axis: int in [0, 2]:
		if absf(dir[axis]) > 0.01:
			var edge := b.end[axis] if dir[axis] > 0.0 else b.position[axis]
			t = minf(t, (edge - from[axis]) / dir[axis])
	return maxf(t, 0.0) if t < INF else 0.0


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


## Room of [param site] in [param streamer], loaded if needed (any floor); null if none or
## too slow. [param waiter] gives the frames to wait on.
static func load_site(waiter: Node, streamer: InteriorStreamer, site: int) -> InteriorRoom:
	if site < 0:
		return null
	var t_end := Time.get_ticks_msec() + InteriorHome.LOAD_TIMEOUT_MS
	if streamer.room_of(site) == null:
		streamer.request_floor(site, 0)
	while streamer.room_of(site) == null and Time.get_ticks_msec() < t_end:
		await waiter.get_tree().process_frame
	return streamer.room_of(site)


## Loads the floor of the own door of [param house_id] in [param site]; world point in the
## hallway in front of it, INF if there is none or loading takes too long.
static func hallway_spot(
	waiter: Node, streamer: InteriorStreamer, site: int, house_id: String
) -> Vector3:
	if site < 0:
		return Vector3.INF
	var t_end := Time.get_ticks_msec() + InteriorHome.LOAD_TIMEOUT_MS
	var r := await load_site(waiter, streamer, site)
	var d := HomeDoors.door_of(r, house_id)
	if d.is_empty():
		return Vector3.INF
	var stock := int(d["stock"])
	if r.current_floor != stock:
		streamer.request_floor(site, stock)
	while r.current_floor != stock and Time.get_ticks_msec() < t_end:
		await waiter.get_tree().process_frame
	if r.current_floor != stock:
		return Vector3.INF
	# In front of the door, not in its opening.
	var spot: Vector3 = (d["pos"] as Vector3) - (d["rein"] as Vector3) * OFF_DOOR
	return r.to_global(spot + Vector3(0, r.floor_y(stock), 0))
