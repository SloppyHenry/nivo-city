class_name CarReach
extends RefCounted
## The car a figure on foot reaches ([PlayerModeRules.pick]): an AI car in traffic (its index),
## the last borrowed car, the own car, or a locked one (parked city cars, other players' cars).
## Distances are measured to the vehicle's actual body boxes (so long buses are reachable along
## their full length) with a gentle preference for the vehicle the figure is facing.

## Maximum vertical distance (m) between figure and car so upper floors and
## underground apartment instances never reach cars on the street.
const MAX_DY := 2.5
## Extra score (m) added when a vehicle is directly behind the figure instead of in front.
const FACING_BIAS := 0.35
## Only cars closer than this (m, centre) are checked for collision; a bus is 15 m long.
const CAR_NEAR := 10.0


## Collision boxes Vector3(x, z, yaw) of the AI cars in [param traffic] (may be null) and the
## [param standing] cars (`func(at: Vector2) -> Array[Vector3]`) near [param at].
static func boxes_near(
	traffic: VehicleTraffic, standing: Callable, at: Vector2
) -> PackedVector3Array:
	var out := PackedVector3Array()
	if standing.is_valid():
		out.append_array(PackedVector3Array(standing.call(at) as Array[Vector3]))
	if traffic == null:
		return out
	for v: Vehicle in traffic.vehicles:
		if Vector2(v.position.x, v.position.z).distance_squared_to(at) < CAR_NEAR * CAR_NEAR:
			out.append_array(PackedVector3Array(v.hit_boxes()))
	return out


## Returns [constant PlayerModeSwitch.NO_CAR] if [param pos] is far above/below street level.
static func near_at(
	pos: Vector3,
	ground_y: float,
	vehicles: Array,
	drive: DriveController,
	locked: Callable,
	radius: float,
	yaw: float = NAN
) -> int:
	if not is_nan(ground_y) and absf(pos.y - ground_y) > MAX_DY:
		return PlayerModeSwitch.NO_CAR
	var facing := Vector2.ZERO if is_nan(yaw) else Vector2(sin(yaw), cos(yaw))
	return near(Vector2(pos.x, pos.z), vehicles, drive, locked, radius, pos.y, facing)


## Index of the AI car in [param vehicles], or [constant PlayerModeSwitch.PARKED_CAR],
## [constant PlayerModeSwitch.OWN_CAR], [constant PlayerModeSwitch.LOCKED_CAR],
## [constant PlayerModeSwitch.NO_CAR]. [param locked] gives the distance to the nearest locked
## car from a point (INF = none).
static func near(
	at: Vector2,
	vehicles: Array,
	drive: DriveController,
	locked: Callable,
	radius: float,
	at_y: float = NAN,
	facing: Vector2 = Vector2.ZERO
) -> int:
	var best_i := -1
	var best_dist := INF
	var best_score := INF
	for i: int in vehicles.size():
		var v := vehicles[i] as Vehicle
		if v == null or (not is_nan(at_y) and absf(v.position.y - at_y) > MAX_DY):
			continue
		var d := _vehicle_dist(v, at)
		if d > radius:
			continue
		var score := _score(d, at, Vector2(v.position.x, v.position.z), facing)
		if score < best_score:
			best_score = score
			best_dist = d
			best_i = i
	var shut := maxf(0.0, float(locked.call(at)) - CarBoxHit.HALF.x) if locked.is_valid() else INF
	var kind := PlayerModeRules.pick(
		best_dist, _dist(drive.parked, at, at_y), _dist(drive.own, at, at_y), shut, radius
	)
	match kind:
		PlayerModeRules.Kind.AI:
			return best_i
		PlayerModeRules.Kind.BORROWED:
			return PlayerModeSwitch.PARKED_CAR
		PlayerModeRules.Kind.OWN:
			return PlayerModeSwitch.OWN_CAR
		PlayerModeRules.Kind.LOCKED:
			return PlayerModeSwitch.LOCKED_CAR
	return PlayerModeSwitch.NO_CAR


static func _vehicle_dist(v: Vehicle, at: Vector2) -> float:
	var best := INF
	for box: Vector3 in v.hit_boxes():
		best = minf(best, CarBoxHit.distance_to(at, box))
	return best


static func _dist(car: PlayerCar, at: Vector2, at_y: float = NAN) -> float:
	if car == null or car.water != null and car.water.engine_dead():
		return INF
	if not is_nan(at_y) and absf(car.position.y - at_y) > MAX_DY:
		return INF
	return CarBoxHit.distance_to(at, Vector3(car.position.x, car.position.z, car.physics.yaw))


static func _score(dist: float, at: Vector2, target: Vector2, facing: Vector2) -> float:
	if facing == Vector2.ZERO:
		return dist
	var delta := target - at
	if delta.length_squared() < 0.0001:
		return dist
	return dist + FACING_BIAS * (1.0 - facing.dot(delta.normalized()))
