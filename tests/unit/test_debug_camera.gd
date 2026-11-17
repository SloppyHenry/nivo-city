extends "res://tests/test_case.gd"
## Tests für die Orbit-Geometrie der DebugCamera (reine Rechenfunktionen).


## Bei yaw = pitch = 0 liegt die Kamera hinter dem Ziel auf der z-Achse.
func test_orbit_position_straight_behind() -> void:
	var pos: Vector3 = DebugCamera.orbit_position(Vector3.ZERO, 0.0, 0.0, 10.0)
	assert_almost_eq(pos.x, 0.0)
	assert_almost_eq(pos.y, 0.0)
	assert_almost_eq(pos.z, 10.0)


## Pitch 90°: die Kamera sitzt direkt über dem Ziel.
func test_orbit_position_from_above() -> void:
	var pos: Vector3 = DebugCamera.orbit_position(Vector3.ZERO, 0.0, PI / 2.0, 5.0)
	assert_almost_eq(pos.y, 5.0, 0.001)
	assert_almost_eq(pos.x, 0.0, 0.001)
	assert_almost_eq(pos.z, 0.0, 0.001)


## Der Abstand zum Ziel ist unabhängig von den Winkeln genau der Radius.
func test_orbit_position_keeps_distance() -> void:
	var center := Vector3(1.0, 2.0, 3.0)
	var pos: Vector3 = DebugCamera.orbit_position(center, 0.7, 0.4, 20.0)
	assert_almost_eq((pos - center).length(), 20.0, 0.001)


## Die Startwerte ergeben die Kameraposition des Mockups (42, 58, 52).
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


## Unter dem Boden wird die Kamera auf [clearance] angehoben, darüber bleibt sie.
func test_clamp_above_flat_ground() -> void:
	var low := DebugCamera.clamp_above_ground(Vector3(10.0, -5.0, 10.0), 2.0)
	assert_almost_eq(low.y, 2.0, 0.001)
	var high := DebugCamera.clamp_above_ground(Vector3(10.0, 50.0, 10.0), 2.0)
	assert_almost_eq(high.y, 50.0, 0.001)


## Die Kamera-Position selbst bleibt über dem Boden, auch bei flachster Neigung.
func test_camera_stays_above_ground() -> void:
	var cam := DebugCamera.new()
	cam._cur_target = Vector3(0.0, -50.0, 0.0)
	cam._cur_yaw = 0.0
	cam._cur_pitch = DebugCamera.MIN_PITCH
	cam._cur_distance = 10.0
	var pos: Vector3 = cam.call("_camera_position")
	assert_true(pos.y >= DebugCamera.MIN_GROUND_CLEARANCE - 0.001, "über dem Boden")
	cam.free()
