class_name CarReach
extends RefCounted
## The car a figure on foot reaches ([PlayerModeRules.pick]): an AI car in traffic (its index),
## the last borrowed car, the own car, or a locked one (parked city cars, other players' cars).


## Index of the AI car in [param vehicles], or [constant PlayerModeSwitch.PARKED_CAR],
## [constant PlayerModeSwitch.OWN_CAR], [constant PlayerModeSwitch.LOCKED_CAR],
## [constant PlayerModeSwitch.NO_CAR]. [param locked] gives the distance to the nearest locked
## car from a point (INF = none).
static func near(
	at: Vector2, vehicles: Array, drive: DriveController, locked: Callable, radius: float
) -> int:
	var points: Array[Vector2] = []
	for v: Vehicle in vehicles:
		points.append(Vector2(v.position.x, v.position.z))
	var i := DriveController.pick_index(points, at, radius)
	var ai := points[i].distance_to(at) if i >= 0 else INF
	var shut := float(locked.call(at)) if locked.is_valid() else INF
	var kind := PlayerModeRules.pick(
		ai, _dist(drive.parked, at), _dist(drive.own, at), shut, radius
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


static func _dist(car: PlayerCar, at: Vector2) -> float:
	return INF if car == null else Vector2(car.position.x, car.position.z).distance_to(at)
