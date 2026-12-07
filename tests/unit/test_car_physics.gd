extends "res://tests/test_case.gd"
## Tests for CarPhysics: the arcade driving physics of the player car.

## Fixed simulation step in seconds.
const STEP: float = 0.1
## Simulation durations of the tests in seconds.
const SIM_FULL: float = 10.0
const SIM_1: float = 1.0
const SIM_2: float = 2.0
const SIM_5: float = 5.0
const SIM_HALF: float = 0.5
## Tolerances and thresholds.
const ACCEL_TOL: float = 0.01
const COAST_TOL: float = 0.05
const HIT_TOL: float = 0.001
const AXIS_TOL: float = 0.001
const MIN_RUN: float = 5.0
## Reference values for the speed check.
const SPEED_20: float = 20.0
const FULL_SPEED: float = CarPhysics.ACCEL * SIM_1
## Rectangle, test positions and half map width.
const REKT: Rect2 = Rect2(10.0, -10.0, 20.0, 20.0)
const EDGE_POS: Vector2 = Vector2(9.5, 0.0)
const CENTER_POS: Vector2 = Vector2(15.0, 0.0)
const OVER_POS: Vector2 = Vector2(200.0, 0.0)
const MAP_HALF: float = 100.0


## Simulate for a while with fixed control values.
func _run(car: CarPhysics, seconds: float, throttle: float, steer: float) -> void:
	for _i: int in int(seconds / STEP):
		car.step(STEP, throttle, steer, false)


## Distance of the position to rectangle REKT (0 when overlapping).
func _dist(pos: Vector2) -> float:
	var closest := Vector2(
		clampf(pos.x, REKT.position.x, REKT.end.x), clampf(pos.y, REKT.position.y, REKT.end.y)
	)
	return (pos - closest).length()


## After 1 s full throttle the speed has increased; after 10 s it reaches MAX_SPEED.
func test_accelerates_and_caps() -> void:
	var car := CarPhysics.new()
	_run(car, SIM_1, 1.0, 0.0)
	assert_almost_eq(car.speed, FULL_SPEED, ACCEL_TOL, "nach 1 s Vollgas")
	_run(car, SIM_FULL, 1.0, 0.0)
	assert_eq(car.speed, CarPhysics.MAX_SPEED, "Vollgas begrenzt")


## At yaw 0 the car drives straight toward +z; at yaw π/2 straight toward +x.
func test_moves_forward_along_yaw() -> void:
	var car := CarPhysics.new()
	_run(car, SIM_2, 1.0, 0.0)
	assert_true(car.position.y > MIN_RUN, "fährt nach +z")
	assert_true(absf(car.position.x) < AXIS_TOL, "kein Seitenversatz")
	car.place(Vector2.ZERO, PI * 0.5)
	_run(car, SIM_2, 1.0, 0.0)
	assert_true(car.position.x > MIN_RUN, "fährt nach +x")


## Without throttle the speed coasts down with FRICTION.
func test_coasting_slows_down() -> void:
	var car := CarPhysics.new()
	_run(car, SIM_5, 1.0, 0.0)
	var start: float = car.speed
	_run(car, SIM_2, 0.0, 0.0)
	assert_almost_eq(
		start - car.speed, CarPhysics.FRICTION * SIM_2, COAST_TOL, "Tempo-Verlust beim Auslaufen"
	)


## Full brake stops at 0, never negative.
func test_brake_stops() -> void:
	var car := CarPhysics.new()
	car.speed = SPEED_20
	for _i: int in int(SIM_2 / STEP):
		car.step(STEP, 0.0, 0.0, true)
	assert_eq(car.speed, 0.0, "bremst auf genau 0")


## Reverse throttle reaches MAX_REVERSE and stays below it.
func test_reverse() -> void:
	var car := CarPhysics.new()
	_run(car, SIM_5, -1.0, 0.0)
	assert_true(car.speed < 0.0, "fährt rückwärts")
	assert_true(car.speed >= -CarPhysics.MAX_REVERSE, "Rückwärts begrenzt")


## Reverse throttle first brakes the forward speed before going backward.
func test_throttle_back_brakes_first() -> void:
	var car := CarPhysics.new()
	car.speed = FULL_SPEED
	_run(car, SIM_HALF, -1.0, 0.0)
	assert_true(car.speed < FULL_SPEED, "bremst das Tempo")
	assert_true(car.speed > 0.0, "noch nicht rückwärts")


## Right steering turns right (yaw decreases), left turns left.
func test_steer_right_lowers_yaw() -> void:
	var car := CarPhysics.new()
	car.speed = FULL_SPEED
	_run(car, SIM_1, 0.0, 1.0)
	assert_true(car.yaw < 0.0, "rechts senkt den yaw")
	car.place(Vector2.ZERO, 0.0)
	car.speed = FULL_SPEED
	_run(car, SIM_1, 0.0, -1.0)
	assert_true(car.yaw > 0.0, "links hebt den yaw")


## Standing still, the car doesn't turn even when steering.
func test_no_turn_when_standing() -> void:
	var car := CarPhysics.new()
	_run(car, SIM_2, 0.0, 1.0)
	assert_eq(car.yaw, 0.0, "yaw bleibt 0")


## Collision from outside: the car is pushed to HIT_RADIUS distance.
func test_collide_pushes_out() -> void:
	var car := CarPhysics.new()
	car.place(EDGE_POS, 0.0)
	car.speed = FULL_SPEED
	car.collide([REKT], MAP_HALF)
	assert_true(_dist(car.position) >= CarPhysics.HIT_RADIUS - HIT_TOL, "Abstand")
	assert_almost_eq(car.speed, FULL_SPEED * CarPhysics.HIT_SPEED_KEEP, ACCEL_TOL)


## Collision from inside: the car is pushed out through the nearest edge.
func test_collide_inside_rect() -> void:
	var car := CarPhysics.new()
	car.place(CENTER_POS, 0.0)
	car.collide([REKT], MAP_HALF)
	assert_true(_dist(car.position) >= CarPhysics.HIT_RADIUS - HIT_TOL, "außen")


## The map edge clamps the position to half_extent − HIT_RADIUS.
func test_bounds() -> void:
	var car := CarPhysics.new()
	car.place(OVER_POS, 0.0)
	car.collide([], MAP_HALF)
	assert_almost_eq(car.position.x, MAP_HALF - CarPhysics.HIT_RADIUS, HIT_TOL, "x begrenzt")
	assert_eq(car.position.y, 0.0, "y unverändert")


## Car collision: rear-end hit stops the car at the body length and damps the speed.
func test_car_hit_pushes_out() -> void:
	var car := CarPhysics.new()
	car.place(Vector2.ZERO, 0.0)
	car.speed = SPEED_20
	var blocker := Vector3(0.0, 3.0, 0.0)
	car.collide_cars([blocker])
	assert_true(car.position.y <= 3.0 - CarBoxHit.HALF.y * 2.0 + HIT_TOL, "hinter dem Auto")
	assert_false(CarBoxHit.overlaps(Vector3(car.position.x, car.position.y, 0.0), blocker))
	assert_almost_eq(car.speed, SPEED_20 * CarPhysics.HIT_SPEED_KEEP, HIT_TOL)


## Obstacle exactly on the car: it is pushed out (shortest way, sideways).
func test_car_hit_on_same_point() -> void:
	var car := CarPhysics.new()
	car.place(Vector2.ZERO, 0.0)
	car.collide_cars([Vector3.ZERO])
	assert_false(CarBoxHit.overlaps(Vector3(car.position.x, car.position.y, 0.0), Vector3.ZERO))


## Passing: a parked car in the neighbouring lane (2.5 m to the side) is no obstacle.
func test_car_passes_beside_parked_car() -> void:
	var car := CarPhysics.new()
	car.place(Vector2(2.5, -10.0), 0.0)
	var parked: Array[Vector3] = [Vector3(0.0, 0.0, 0.0)]
	for _i: int in 40:
		car.step(0.05, 1.0, 0.0, false)
		car.collide_cars(parked)
	assert_true(car.position.y > 5.0, "vorbeigefahren: %.1f" % car.position.y)
	assert_almost_eq(car.position.x, 2.5, HIT_TOL, "nicht abgedrängt")


## Passing: a moving oncoming car in the other lane doesn't stop the player car.
func test_car_passes_moving_car() -> void:
	var car := CarPhysics.new()
	car.place(Vector2(1.5, -20.0), 0.0)
	var other := Vector3(-1.5, 20.0, PI)
	for _i: int in 60:
		car.step(0.05, 1.0, 0.0, false)
		other.y -= 10.0 * 0.05
		car.collide_cars([other])
	assert_true(car.position.y > 0.0, "aneinander vorbei: %.1f" % car.position.y)
	assert_almost_eq(car.position.x, 1.5, HIT_TOL, "Spur gehalten")


## Oncoming car in the other lane, slightly turned: no hit.
func test_oncoming_car_in_other_lane() -> void:
	assert_false(CarBoxHit.overlaps(Vector3(0, 0, 0.1), Vector3(2.3, 1.0, PI)))
	assert_true(CarBoxHit.overlaps(Vector3(0, 0, 0.0), Vector3(1.5, 1.0, PI)))
	assert_true(CarBoxHit.overlaps(Vector3(0, 0, 0.0), Vector3(1.0, 2.5, PI * 0.5)))


## Person collision: smaller distance, stronger damping.
func test_ped_hit_pushes_out() -> void:
	var car := CarPhysics.new()
	car.place(Vector2.ZERO, 0.0)
	car.speed = SPEED_20
	var blocker := Vector2(0.0, 1.2)
	car.collide_pedestrians([blocker])
	assert_true(
		(car.position - blocker).length() >= CarPhysics.PED_HIT_DISTANCE - HIT_TOL, "Abstand"
	)
	assert_true(car.position.y <= HIT_TOL, "bleibt vor der Person stehen")
	assert_almost_eq(car.speed, SPEED_20 * CarPhysics.PED_SPEED_KEEP, HIT_TOL)


## Distant obstacles don't change position and speed.
func test_hits_ignore_far() -> void:
	var car := CarPhysics.new()
	car.place(Vector2.ZERO, 0.0)
	car.speed = SPEED_20
	car.collide_cars([Vector3(0.0, 10.0, 0.0)])
	car.collide_pedestrians([Vector2(2.0, 10.0)])
	assert_eq(car.position, Vector2.ZERO, "Position unverändert")
	assert_eq(car.speed, SPEED_20, "Tempo unverändert")


## Side case: a car overlapping from the side is pushed out sideways.
func test_side_hit_pushes_out() -> void:
	var car := CarPhysics.new()
	car.place(Vector2(1.5, 0.0), 0.0)
	car.collide_cars([Vector3.ZERO])
	assert_true(car.position.x >= CarBoxHit.HALF.x * 2.0 - HIT_TOL, "seitlich hinaus")
	assert_eq(car.position.y, 0.0, "y unverändert")

## Summary: checked are acceleration and limit, driving along
## yaw, coasting, braking, reverse, braking before reverse, steering
## right and left, no turning while standing, collision from outside and
## inside and the map edge; plus car and person collisions (pushing
## out, standing backward on the obstacle, distant and side cases).
