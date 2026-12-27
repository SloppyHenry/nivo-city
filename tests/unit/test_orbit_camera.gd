extends "res://tests/test_case.gd"
## Camera on foot: limits, avoiding buildings, walking relative to the camera.


func test_pitch_and_zoom_are_limited() -> void:
	var cam := OrbitCamera.new()
	cam.look(0.0, -9.0)
	assert_almost_eq(cam.pitch, deg_to_rad(-60.0), 0.001, "unten")
	cam.look(0.0, 9.0)
	assert_almost_eq(cam.pitch, deg_to_rad(40.0), 0.001, "oben")
	cam.zoom(99.0)
	assert_eq(cam.distance, OrbitCamera.DIST_MAX)
	cam.zoom(-99.0)
	assert_eq(cam.distance, OrbitCamera.DIST_MIN)
	cam.look(TAU * 3.0 + 0.5, 0.0)
	assert_almost_eq(cam.yaw, -0.5, 0.001, "rundum ohne Grenze")
	cam.free()


func test_camera_stops_before_a_wall_and_the_ground() -> void:
	var pivot := Vector3(0.0, 1.4, 0.0)
	var lots: Array[Rect2] = [Rect2(-5.0, -10.0, 10.0, 8.0)]
	var back := Vector3(0.0, 0.0, -1.0)
	var free := OrbitCamera.free_distance(pivot, back, 4.5, lots)
	assert_almost_eq(free, 2.0 - OrbitCamera.WALL_GAP, 0.01, "vor der Wand")
	var none: Array[Rect2] = []
	assert_eq(OrbitCamera.free_distance(pivot, back, 4.5, none), 4.5, "frei")
	var down := Vector3(0.0, -0.6, -0.8)
	var low := OrbitCamera.free_distance(pivot, down, 4.5, none)
	assert_true(pivot.y + down.y * low >= OrbitCamera.MIN_HEIGHT - 0.001, "über dem Boden")


func test_movement_follows_the_camera() -> void:
	var ahead := AvatarController.wish_direction(Vector2(0.0, 1.0), PI / 2.0)
	assert_true(ahead.distance_to(Vector2(1.0, 0.0)) < 0.001, "vor = Blickrichtung")
	var right := AvatarController.wish_direction(Vector2(1.0, 0.0), 0.0)
	assert_true(right.distance_to(Vector2(-1.0, 0.0)) < 0.001, "rechts bei Blick nach +z")
	assert_true(AvatarController.wish_direction(Vector2(1.0, 1.0), 0.0).length() <= 1.001)


func test_figure_turns_into_walking_direction() -> void:
	var figure := AvatarController.new()
	var lots: Array[Rect2] = []
	figure.setup(lots)
	for _i: int in 90:
		figure.step(1.0 / 60.0, Vector2(1.0, 0.0), false)
	assert_almost_eq(figure.yaw, PI / 2.0, 0.01)
	figure.free()


func test_controls_settings_round_trip() -> void:
	var data := SettingsData.new()
	data.controls.look_sensitivity = 9.0
	data.controls.invert_y = true
	var back := SettingsData.from_config(data.to_config())
	assert_eq(back.controls.look_sensitivity, ControlsSettings.MAX_LOOK_SENSITIVITY)
	assert_true(back.controls.invert_y)


func test_houses_above_an_apartment_are_no_walls_for_the_camera() -> void:
	var grid := FootprintGrid.new()
	var house := PackedVector2Array(
		[Vector2(-9, -3), Vector2(9, -3), Vector2(9, -1), Vector2(-9, -1)]
	)
	grid.add(house)
	var cam := OrbitCamera.new()
	cam.walls = grid
	cam.pitch = 0.0
	var none: Array[Rect2] = []
	cam.follow(Vector3(0, 1.4, 0), none, 0.0)
	assert_true(cam._current < 1.5, "in the street the house stops it")
	cam.follow(Vector3(0, InteriorStreamer.INSTANCE_Y + 1.4, 0), none, 0.0)
	assert_eq(cam._current, OrbitCamera.INDOOR_DIST_MAX, "below the map it does not")
	cam.free()


func test_over_the_shoulder_the_camera_moves_aside_and_closer() -> void:
	var cam := OrbitCamera.new()
	cam.pitch = 0.0
	cam.shoulder = true
	var none: Array[Rect2] = []
	var pivot := Vector3(0, 1.4, 0)
	cam.follow(pivot, none, 0.0)
	assert_almost_eq(cam._current, OrbitCamera.SHOULDER_DIST, 0.001)
	var aside := cam._shoulder_offset(pivot, 0.0, Callable())
	assert_almost_eq(aside.x, -OrbitCamera.SHOULDER_SIDE, 0.001, "to the right of +z")
	var wall := func(_from: Vector3, at: Vector3) -> Vector3:
		return Vector3(maxf(at.x, -0.5), at.y, at.z)
	aside = cam._shoulder_offset(pivot, 0.0, wall)
	assert_almost_eq(aside.x, -0.5 + OrbitCamera.WALL_GAP, 0.001, "a wall beside holds it")
	cam._current = 0.3
	aside = cam._shoulder_offset(pivot, 0.0, Callable())
	assert_true(absf(aside.x) < 0.1, "close to the figure it stays behind")
	cam.shoulder = false
	assert_eq(cam._shoulder_offset(pivot, 0.0, Callable()), Vector3.ZERO, "outside a shop")
	cam.free()


func test_turns_to_a_point_until_the_player_looks_around() -> void:
	var cam := OrbitCamera.new()
	var none: Array[Rect2] = []
	cam.yaw = 3.0
	cam.turn_to(Vector3(5, 1, 5), Vector3(-5, 4, 5))
	cam.follow(Vector3.ZERO, none, 0.02)
	assert_true(absf(angle_difference(cam.yaw, 3.0)) < 0.2, "smoothly, not at once")
	for i: int in 200:
		cam.follow(Vector3.ZERO, none, 0.02)
	assert_almost_eq(angle_difference(cam.yaw, -PI / 2.0), 0.0, 0.01, "along the shorter way")
	assert_almost_eq(cam.pitch, atan2(3.0, 10.0), 0.01, "up to the middle of the screen")
	cam.look(0.5, 0.0)
	var own := cam.yaw
	cam.follow(Vector3.ZERO, none, 0.02)
	assert_eq(cam.yaw, own, "afterwards the view is free")
	cam.turn_to(Vector3.ZERO, Vector3(0, 0, 9))
	cam.follow(Vector3.ZERO, none, 0.02)
	cam.look(0.05, 0.0)
	own = cam.yaw
	cam.follow(Vector3.ZERO, none, 0.02)
	assert_eq(cam.yaw, own, "looking around ends the turn")
	cam.free()


func _check_surface_sweep(label: String, pivot: Vector3, ground: Callable) -> void:
	var cam := OrbitCamera.new()
	cam.ground = ground
	cam.floor_y = -INF
	var none: Array[Rect2] = []
	for yi: int in 8:
		cam.yaw = -PI + yi * TAU / 8.0
		for pi: int in 5:
			cam.pitch = lerpf(OrbitCamera.PITCH_MIN, OrbitCamera.PITCH_MAX, float(pi) / 4.0)
			for dist: float in [OrbitCamera.DIST_MIN, OrbitCamera.DIST_START, OrbitCamera.DIST_MAX]:
				cam.distance = dist
				cam.follow(pivot, none, 0.0)
				var at := pivot - cam.view_direction() * cam._current
				var gy := float(ground.call(at.x, at.z, at.y))
				assert_true(
					at.y >= gy + OrbitCamera.MIN_HEIGHT - 0.05,
					(
						"%s yaw=%.1f pitch=%.2f dist=%.1f: cam.y=%.2f < g=%.2f+gap"
						% [label, cam.yaw, cam.pitch, dist, at.y, gy]
					)
				)
	cam.free()


func test_camera_stays_above_slope_hilltop_hollow_bridge_and_flat() -> void:
	var slope := func(x: float, _z: float, _n: float) -> float: return 10.0 + x * 0.45
	var hilltop := func(x: float, z: float, _n: float) -> float:
		return 16.0 - 0.04 * (x * x + z * z)
	var hollow := func(x: float, z: float, _n: float) -> float: return 4.0 + 0.04 * (x * x + z * z)
	var bridge := func(x: float, _z: float, near: float) -> float:
		return 8.0 if absf(x) <= 4.0 and near >= 5.5 and near <= 9.2 else 0.0
	var flat := func(_x: float, _z: float, _n: float) -> float: return 12.0
	_check_surface_sweep("slope", Vector3(0.0, 10.0 + OrbitCamera.PIVOT_HEIGHT, 0.0), slope)
	_check_surface_sweep("hilltop", Vector3(0.0, 16.0 + OrbitCamera.PIVOT_HEIGHT, 0.0), hilltop)
	_check_surface_sweep("hollow", Vector3(0.0, 4.0 + OrbitCamera.PIVOT_HEIGHT, 0.0), hollow)
	_check_surface_sweep("bridge", Vector3(0.0, 8.0 + OrbitCamera.PIVOT_HEIGHT, 0.0), bridge)
	_check_surface_sweep("flat", Vector3(0.0, 12.0 + OrbitCamera.PIVOT_HEIGHT, 0.0), flat)


func test_slope_shortens_distance_and_enclosed_keeps_ground_off() -> void:
	var slope := func(x: float, _z: float, _n: float) -> float: return 10.0 + x * 0.5
	var pivot := Vector3(0.0, 10.0 + OrbitCamera.PIVOT_HEIGHT, 0.0)
	var cam := OrbitCamera.new()
	cam.ground = slope
	cam.floor_y = -INF
	cam.yaw = -PI * 0.5  # camera behind at +x (uphill)
	cam.pitch = 0.0
	cam.distance = 8.0
	cam.follow(pivot, [] as Array[Rect2], 0.0)
	assert_true(cam._current < 3.0, "uphill slope shortens camera distance")
	cam.enclosed = true
	cam.follow(pivot, [] as Array[Rect2], 0.0)
	assert_eq(cam._current, OrbitCamera.INDOOR_DIST_MAX, "enclosed ignores terrain")
	cam.free()
