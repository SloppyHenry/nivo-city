class_name ProbeStart
extends RefCounted
## "Hier starten": where the test run begins under the editor camera. On a street (within
## [constant STREET_NEAR]) in the car on that street, otherwise on foot. A spot in water or in a
## building moves to the nearest valid point (rings outwards, [constant STEP] m apart).

## Closer than this to a street: the run starts in the car.
const STREET_NEAR := 12.0
const STEP := 4.0
const MAX_RADIUS := 400.0

enum Kind { FOOT, CAR }


## Start for camera point [param spot]: {kind, pos, yaw, moved}. [param blocked] says whether a
## point is invalid (water, building), [param street] gives the nearest street {pos, dir}
## or {}. Without any valid point nearby the spot itself (moved = false).
static func choose(spot: Vector2, blocked: Callable, street: Callable) -> Dictionary:
	var at := spot if not bool(blocked.call(spot)) else nearest_free(spot, blocked)
	var s: Dictionary = street.call(at)
	if not s.is_empty() and (s["pos"] as Vector2).distance_to(at) <= STREET_NEAR:
		var dir: Vector2 = s["dir"]
		return {
			"kind": Kind.CAR,
			"pos": s["pos"],
			"yaw": atan2(dir.x, dir.y),
			"moved": at != spot,
		}
	return {"kind": Kind.FOOT, "pos": at, "yaw": 0.0, "moved": at != spot}


## Nearest point around [param spot] that is not [param blocked]; [param spot] if none.
static func nearest_free(spot: Vector2, blocked: Callable) -> Vector2:
	var r := STEP
	while r <= MAX_RADIUS:
		var n := maxi(8, int(TAU * r / STEP))
		var best := Vector2.INF
		for i: int in n:
			var a := TAU * float(i) / float(n)
			var p := spot + Vector2(cos(a), sin(a)) * r
			if not bool(blocked.call(p)):
				best = p
				break
		if best != Vector2.INF:
			return best
		r += STEP
	return spot


## The checks for [param map] with terrain [param field] (may be null) and building
## footprints [param walls] (may be null): {blocked, street}.
static func checks(map: MapData, field: HeightField, walls: FootprintGrid) -> Dictionary:
	var blocked := func(p: Vector2) -> bool:
		if field != null and not field.area().grow(-field.cell).has_point(p):
			return true  # outside the map
		if field != null and field.is_water_at(p.x, p.y):
			return true
		var y := field.height_at(p.x, p.y) + 1.0 if field != null else 1.0
		return walls != null and walls.blocks(Vector3(p.x, y, p.y))
	var street := func(p: Vector2) -> Dictionary: return MapGeometry.nearest_street(map, p, true)
	return {"blocked": blocked, "street": street}
