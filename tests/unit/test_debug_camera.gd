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
