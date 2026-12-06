extends "res://tests/test_case.gd"
## Tests for the orbit geometry of the DebugCamera (pure computation functions).


## With yaw = pitch = 0 the camera sits behind the target on the z axis.
func test_orbit_position_straight_behind() -> void:
	var pos: Vector3 = DebugCamera.orbit_position(Vector3.ZERO, 0.0, 0.0, 10.0)
	assert_almost_eq(pos.x, 0.0)
	assert_almost_eq(pos.y, 0.0)
	assert_almost_eq(pos.z, 10.0)


## Pitch 90°: the camera sits directly above the target.
func test_orbit_position_from_above() -> void:
	var pos: Vector3 = DebugCamera.orbit_position(Vector3.ZERO, 0.0, PI / 2.0, 5.0)
	assert_almost_eq(pos.y, 5.0, 0.001)
	assert_almost_eq(pos.x, 0.0, 0.001)
	assert_almost_eq(pos.z, 0.0, 0.001)


## The distance to the target is exactly the radius, independent of the angles.
func test_orbit_position_keeps_distance() -> void:
	var center := Vector3(1.0, 2.0, 3.0)
	var pos: Vector3 = DebugCamera.orbit_position(center, 0.7, 0.4, 20.0)
	assert_almost_eq((pos - center).length(), 20.0, 0.001)


## The start values give the camera position of the look reference (42, 58, 52).
func test_start_values_match_mockup() -> void:
	var pos: Vector3 = (
		DebugCamera
		. orbit_position(
			DebugCamera.START_TARGET,
			DebugCamera.START_YAW,
			DebugCamera.START_PITCH,
			DebugCamera.START_DISTANCE,
		)
	)
	assert_almost_eq(pos.x, 42.0, 1.0)
	assert_almost_eq(pos.y, 58.0, 1.0)
	assert_almost_eq(pos.z, 52.0, 1.0)


## Below the ground the camera is lifted to [clearance], above it it stays.
func test_clamp_above_flat_ground() -> void:
	var low := DebugCamera.clamp_above_ground(Vector3(10.0, -5.0, 10.0), 2.0)
	assert_almost_eq(low.y, 2.0, 0.001)
	var high := DebugCamera.clamp_above_ground(Vector3(10.0, 50.0, 10.0), 2.0)
	assert_almost_eq(high.y, 50.0, 0.001)


## The camera position itself stays above the ground, even at the flattest pitch.
func test_camera_stays_above_ground() -> void:
	var cam := DebugCamera.new()
	cam._cur_target = Vector3(0.0, -50.0, 0.0)
	cam._cur_yaw = 0.0
	cam._cur_pitch = DebugCamera.MIN_PITCH
	cam._cur_distance = 10.0
	var pos: Vector3 = cam.call("_camera_position")
	assert_true(pos.y >= DebugCamera.MIN_GROUND_CLEARANCE - 0.001, "über dem Boden")
	cam.free()
