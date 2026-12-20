class_name CarReach
extends RefCounted
## The car a figure on foot reaches ([PlayerModeRules.pick]): an AI car in traffic (its index),
## the last borrowed car, the own car, or a locked one (parked city cars, other players' cars).

## Maximum vertical distance (m) between figure and car so upper floors and
## underground apartment instances never reach cars on the street.
const MAX_DY := 2.5


## Returns [constant PlayerModeSwitch.NO_CAR] if [param pos] is far above/below street level.
static func near_at(
	pos: Vector3,
	ground_y: float,
	vehicles: Array,
	drive: DriveController,
	locked: Callable,
	radius: float
) -> int:
	if not is_nan(ground_y) and absf(pos.y - ground_y) > MAX_DY:
		return PlayerModeSwitch.NO_CAR
	return near(Vector2(pos.x, pos.z), vehicles, drive, locked, radius, pos.y)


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
	at_y: float = NAN
) -> int:
	var points: Array[Vector2] = []
	for v: Vehicle in vehicles:
		if not is_nan(at_y) and absf(v.position.y - at_y) > MAX_DY:
			points.append(Vector2(INF, INF))
		else:
			points.append(Vector2(v.position.x, v.position.z))
	var i := DriveController.pick_index(points, at, radius)
	var ai := points[i].distance_to(at) if i >= 0 else INF
	var shut := float(locked.call(at)) if locked.is_valid() else INF
	var kind := PlayerModeRules.pick(
		ai, _dist(drive.parked, at, at_y), _dist(drive.own, at, at_y), shut, radius
	)
	match kind:
		PlayerModeRules.Kind.AI:
			return i
		PlayerModeRules.Kind.BORROWED:
			return PlayerModeSwitch.PARKED_CAR
		PlayerModeRules.Kind.OWN:
			return PlayerModeSwitch.OWN_CAR
		PlayerModeRules.Kind.LOCKED:
			return PlayerModeSwitch.LOCKED_CAR
	return PlayerModeSwitch.NO_CAR


static func _dist(car: PlayerCar, at: Vector2, at_y: float = NAN) -> float:
	if car == null:
		return INF
	if not is_nan(at_y) and absf(car.position.y - at_y) > MAX_DY:
		return INF
	return Vector2(car.position.x, car.position.z).distance_to(at)
