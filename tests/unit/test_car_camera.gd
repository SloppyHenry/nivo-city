extends "res://tests/test_case.gd"
## The camera behind the car never dives under the ground.

const CAR_Y := 10.0
const BEHIND := Vector3(0.0, CAR_Y + PlayerCarCamera.CAM_HEIGHT, -PlayerCarCamera.CAM_BACK)


func _raised(ground: Callable) -> float:
	var car := PlayerCar.new()
	car.position = Vector3(0.0, CAR_Y, 0.0)
	var cam := PlayerCarCamera.new(car)
	cam.ground = ground
	var at := cam.raised(BEHIND)
	car.free()
	return at.y


func test_climbs_going_down_and_stays_else() -> void:
	var down := func(_x: float, z: float, _n: float) -> float: return CAR_Y - z * 0.45
	var high := _raised(down)
	assert_true(high >= CAR_Y + PlayerCarCamera.CAM_BACK * 0.45 + PlayerCarCamera.CLEAR - 0.01)
	var up := func(_x: float, z: float, _n: float) -> float: return CAR_Y + z * 0.3
	assert_almost_eq(_raised(up), BEHIND.y, 1e-3, "uphill")
	var side := func(x: float, _z: float, _n: float) -> float: return CAR_Y + x * 0.4
	assert_almost_eq(_raised(side), BEHIND.y, 1e-3, "sideways")


func test_a_crest_between_car_and_camera_is_seen_over() -> void:
	var crest := func(_x: float, z: float, _n: float) -> float:
		return CAR_Y + (2.2 if z < -4.0 and z > -5.5 else 0.0)
	var y := _raised(crest)
	var from := CAR_Y + PlayerCarCamera.LOOK_HEIGHT + 0.6
	assert_true(lerpf(from, y, 4.5 / 9.0) > CAR_Y + 2.2, "sight line over the crest")


func test_a_roof_over_the_car_does_not_count() -> void:
	var tunnel := func(_x: float, _z: float, _n: float) -> float: return CAR_Y + 6.0
	assert_almost_eq(_raised(tunnel), BEHIND.y, 1e-3, "tunnel")
	var bridge := func(_x: float, _z: float, near: float) -> float:
		return CAR_Y + 5.0 if near > CAR_Y + 3.0 else CAR_Y
	assert_almost_eq(_raised(bridge), BEHIND.y, 1e-3, "under a bridge")


## Over the roof of a bus the road shows: the sight line past the front edge of the roof meets the
## ground this far (m) before the bus.
func _blind(length: float, height: float) -> float:
	var at := PlayerCarCamera.stand(length, height)
	assert_true(at.x > length * 0.5 + 3.0, "clear of the rear: %s" % at)
	return height * (at.x + length * 0.5) / (at.y - height)


func test_large_vehicles_are_looked_over() -> void:
	var usual := Vector2(PlayerCarCamera.CAM_BACK, PlayerCarCamera.CAM_HEIGHT)
	assert_eq(PlayerCarCamera.stand(4.9, 1.4), usual, "a car as before")
	assert_true(_blind(11.4, 3.29) < 20.0, "city bus %f" % _blind(11.4, 3.29))
	assert_true(_blind(15.1, 3.29) < 20.0, "articulated bus")
	assert_true(_blind(10.8, 5.28) < 30.0, "double decker")


func test_zoom_moves_away_and_keeps_its_limits() -> void:
	var controls: ControlsSettings = Settings.data.controls
	var before := [controls.car_zoom, controls.big_zoom]
	controls.car_zoom = 1.0
	controls.big_zoom = 1.0
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	assert_true(VehicleZoom.take(wheel, true, null))
	assert_true(controls.big_zoom > 1.05, "further away")
	assert_eq(controls.car_zoom, 1.0, "cars keep their own")
	for _i: int in 40:
		VehicleZoom.take(wheel, true, null)
	assert_eq(controls.big_zoom, VehicleZoom.MAX)
	assert_eq(VehicleZoom.next_step(1.0), 1.5)
	assert_eq(VehicleZoom.next_step(2.0), 0.75, "around")
	controls.car_zoom = before[0]
	controls.big_zoom = before[1]


func test_outside_the_view_stays_while_standing() -> void:
	var head := CarHead.new()
	head.mouse(Vector2(1.0, 2.0), false)
	assert_almost_eq(head.look.y, -CarHead.PITCH_DOWN_OUTSIDE, 0.001, "steeply from above")
	var turned := head.look
	for _i: int in 600:
		head.step(1.0 / 60.0, 0.0, false, 0.0)
	assert_eq(head.look, turned, "standing")
	for _i: int in 600:
		head.step(1.0 / 60.0, 0.0, false, 10.0)
	assert_eq(head.look, Vector2.ZERO, "back behind the vehicle while driving")
