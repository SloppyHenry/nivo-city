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


## Höhenfeld mit konstanter Höhe [h] über Meer (3x3 Zellen à 20 m ab (-20, -20)).
func _flat_field(h: float) -> HeightField:
	var field := HeightField.new()
	field.size = 3
	field.cell = 20.0
	field.origin = Vector2(-20.0, -20.0)
	field.heights = PackedFloat32Array()
	field.heights.resize(9)
	for i: int in range(9):
		field.heights[i] = h
	return field


## Ohne Höhenfeld bleibt die Position unverändert.
func test_clamp_without_ground_keeps_pos() -> void:
	var pos := Vector3(1.0, -9.0, 2.0)
	assert_eq(DebugCamera.clamp_above_ground(pos, null, 2.0), pos)


## Auf ebenem Gelände (212 m = Datum) liegt die Kamera mindestens 2 m hoch.
func test_clamp_above_flat_ground() -> void:
	var field := _flat_field(212.0)
	var low := DebugCamera.clamp_above_ground(Vector3(10.0, -5.0, 10.0), field, 2.0)
	assert_almost_eq(low.y, 2.0, 0.001)
	var high := DebugCamera.clamp_above_ground(Vector3(10.0, 50.0, 10.0), field, 2.0)
	assert_almost_eq(high.y, 50.0, 0.001)


## Über einer Kuppe (300 m in der Mittelzelle) wird die Kamera angehoben.
func test_clamp_above_hill() -> void:
	var field := _flat_field(212.0)
	field.heights[4] = 300.0
	var on_hill := DebugCamera.clamp_above_ground(Vector3(0.0, 10.0, 0.0), field, 2.0)
	assert_almost_eq(on_hill.y, 300.0 - HeightField.DATUM + 2.0, 0.5)
	var beside := DebugCamera.clamp_above_ground(Vector3(30.0, 10.0, 0.0), field, 2.0)
	assert_almost_eq(beside.y, 10.0, 0.001)


## Die Kamera-Position selbst bleibt mit Höhenfeld über dem Gelände (400 m = 188 m über Datum).
func test_camera_stays_above_ground() -> void:
	var cam := DebugCamera.new()
	cam.ground = _flat_field(400.0)
	cam._cur_target = Vector3.ZERO
	cam._cur_yaw = 0.0
	cam._cur_pitch = DebugCamera.MIN_PITCH
	cam._cur_distance = 380.0
	var pos: Vector3 = cam.call("_camera_position")
	assert_almost_eq(pos.y, 400.0 - HeightField.DATUM + 2.0, 0.5)
	cam.free()
