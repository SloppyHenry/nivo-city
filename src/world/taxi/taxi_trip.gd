class_name TaxiTrip
extends RefCounted
## One driving taxi: a [PlayerCar] in taxi look that follows a route. Rust
## ([code]TaxiRideNative[/code]) decides the path on the right-hand lane and the speed; here only
## the free road ahead is measured and the pose, wheels and camera are shown.

const NATIVE := &"TaxiRideNative"
## Cars ahead count within this sideways distance and this far ahead, in m.
const AHEAD_SIDE := 2.2
const AHEAD_M := 45.0
## Half length of a car known only by its middle point, in m.
const POINT_HALF := 2.3
## Held up this close to the goal for this long (a car parks there): it stops where it is.
const BLOCKED_END_M := 25.0
const BLOCKED_S := 1.5
## Passenger eye: middle of the back seat, looking between the front seats (from the driver's
## eye height and position along the car, +z front).
const BACK_SEAT := Vector3(0.0, 0.14, -0.95)

var car: PlayerCar
var arrived := false
## Metres left on the way.
var left_m := 0.0
var _native: RefCounted = null
var _blocked := 0.0


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## A taxi at [param at] facing [param yaw] under [param parent] (next to the city life).
static func make(parent: Node, at: Vector2, yaw: float) -> TaxiTrip:
	var trip := TaxiTrip.new()
	var car := PlayerCar.new()
	car.name = "Taxi"
	parent.add_child(car)
	car.setup(TaxiLook.COLOR, [], 1.0e6, TaxiLook.TYPE)
	car.set_physics_process(false)
	TaxiLook.dress(car, car.model)
	var eye := car.eye_local()
	car.seat = Vector3(0.0, eye.y, eye.z) + BACK_SEAT
	car.place(at, yaw)
	trip.car = car
	trip._native = ClassDB.instantiate(NATIVE)
	return trip


## Starts along [param way] {punkte, spuren, rand} ([MobilNet]) from where the car stands.
func begin(way: Dictionary) -> void:
	arrived = false
	_blocked = 0.0
	var at := car.physics.position
	left_m = float(_native.call(&"begin", at.x, at.y, JSON.stringify(way)))


## Stops at once.
func halt() -> void:
	_native.call(&"halt")
	car.physics.speed = 0.0


## One step of [param delta] s past the cars [param others] and the [param points] (middles of
## other cars: parked, waiting taxis, the player's); shows the pose.
func step(delta: float, others: Array[Vehicle], points := PackedVector2Array()) -> void:
	var free := minf(free_ahead(others), free_of(points))
	var r: PackedFloat64Array = _native.call(&"step", delta, free)
	car.physics.position = Vector2(r[0], r[1])
	car.physics.yaw = r[2]
	car.physics.speed = r[3]
	arrived = r[4] > 0.5
	left_m = r[5]
	_blocked = _blocked + delta if free < 3.0 and absf(r[3]) < 0.3 else 0.0
	if not arrived and left_m < BLOCKED_END_M and _blocked > BLOCKED_S:
		_native.call(&"halt")
		arrived = true
	if car.parts != null:
		car.parts.animate(car.physics, delta)
	car.apply_pose()
	car.follow_camera(delta)
	var ratio := absf(car.physics.speed) / CarPhysics.MAX_SPEED
	car.engine.pitch_scale = PlayerCar.ENGINE_PITCH_MIN + PlayerCar.ENGINE_PITCH_GAIN * ratio


## Free road ahead of the taxi in m (bumper to bumper), INF without a car in front.
func free_ahead(others: Array[Vehicle]) -> float:
	var at := car.physics.position
	var f := Vector2(sin(car.physics.yaw), cos(car.physics.yaw))
	var half := car.model.laenge_m * 0.5 if car.model != null else 2.0
	var free := INF
	for v: Vehicle in others:
		if not v.visible:
			continue  # on a guest: not reported by the server, its position is stale
		var rel := Vector2(v.position.x, v.position.z) - at
		var along := rel.dot(f)
		if along <= 0.0 or along > AHEAD_M or absf(rel.cross(f)) > AHEAD_SIDE:
			continue
		free = minf(free, along - half - v.half_length())
	return free


## Free road ahead in m to the nearest of [param points] (car middles) in the lane ahead.
func free_of(points: PackedVector2Array) -> float:
	var at := car.physics.position
	var f := Vector2(sin(car.physics.yaw), cos(car.physics.yaw))
	var half := car.model.laenge_m * 0.5 if car.model != null else 2.0
	var free := INF
	for p: Vector2 in points:
		var rel := p - at
		var along := rel.dot(f)
		if along <= 0.5 or along > AHEAD_M or absf(rel.cross(f)) > AHEAD_SIDE:
			continue
		free = minf(free, along - half - POINT_HALF)
	return free


## Side of the kerb (right of the car) at [param side] m, for getting out.
func kerb(side: float) -> Vector2:
	var right := Vector2(-cos(car.physics.yaw), sin(car.physics.yaw))
	return car.physics.position + right * side


func remove() -> void:
	if is_instance_valid(car):
		car.queue_free()
