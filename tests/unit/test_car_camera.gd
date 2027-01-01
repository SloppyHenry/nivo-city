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
