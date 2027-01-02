extends "res://tests/test_case.gd"
## Tests for the mode switch on foot / car, the perspective and the player figure.

const M := PlayerModeSwitch.Mode
const W := PlayerModeSwitch.Wish
const DT: float = 0.1


## Mode numbers stay as in old saves; 0 (the former bird view) is no mode any more.
func test_mode_numbers() -> void:
	assert_eq([int(M.FUSS), int(M.AUTO), int(M.TAXI)], [1, 2, 3])
	assert_false(PlayerModeRules.is_mode(0), "Vogel weg")
	assert_true(PlayerModeRules.is_mode(M.FUSS))


## The orbit camera switches into first person at eye height and back.
func test_first_person_camera() -> void:
	var cam := OrbitCamera.new()
	cam.pitch = OrbitCamera.PITCH_MIN
	cam.set_first_person(true)
	cam.look(0.0, -2.0)
	assert_almost_eq(cam.pitch, OrbitCamera.FP_PITCH_MIN, 1e-4, "tiefer schauen")
	cam.set_first_person(false)
	assert_almost_eq(cam.pitch, OrbitCamera.PITCH_MIN, 1e-4, "Grenze 3. Person")
	cam.free()


## In first person the figure faces the view, even when walking sideways.
func test_first_person_faces_view() -> void:
	var a := AvatarController.new()
	a.setup([] as Array[Rect2])
	a.camera.set_first_person(true)
	a.camera.yaw = 1.0
	a.step(DT, Vector2(1, 0), false)
	assert_almost_eq(a.yaw, 1.0, 1e-4)
	a.free()


## C/E only boards with a car in range; exiting leads on foot.
func test_car_enter_exit() -> void:
	assert_eq(PlayerModeSwitch.next(M.FUSS, W.CAR, true), M.AUTO, "einsteigen")
	assert_eq(PlayerModeSwitch.next(M.FUSS, W.CAR, false), M.FUSS, "kein Auto nah")
	assert_eq(PlayerModeSwitch.next(M.AUTO, W.CAR, false), M.FUSS, "aussteigen")


## Mode switch and settings share no key with the camera.
func test_mode_keys_leave_camera_alone() -> void:
	var camera := {}
	for action: StringName in InputMap.get_actions():
		if str(action).begins_with("camera_"):
			for code: int in _keys(action):
				camera[code] = action
	assert_true(camera.has(KEY_V), "V kippt die Kamera")
	for action: StringName in [&"toggle_view", &"toggle_drive", &"open_settings"]:
		for code: int in _keys(action):
			assert_false(camera.has(code), "%s: %s" % [action, OS.get_keycode_string(code)])


func _keys(action: StringName) -> Array[int]:
	var codes: Array[int] = []
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			codes.append((event as InputEventKey).physical_keycode)
	return codes


## Without a wish the mode stays.
func test_no_wish_keeps_mode() -> void:
	for m: PlayerModeSwitch.Mode in [M.FUSS, M.AUTO, M.TAXI]:
		assert_eq(PlayerModeSwitch.next(m, W.NONE, true), m)


## Nearest car in range.
func test_nearest() -> void:
	var pts: Array[Vector2] = [Vector2(20, 0), Vector2(3, 1)]
	assert_eq(PlayerModeSwitch.nearest(pts, Vector2.ZERO, 6.0), 1, "nah")
	assert_eq(PlayerModeSwitch.nearest(pts, Vector2(100, 100), 6.0), -1, "keins")


## The figure walks forward, runs faster and stays on the ground.
func test_avatar_walks_and_runs() -> void:
	var a := AvatarController.new()
	var lots: Array[Rect2] = []
	a.setup(lots)
	a.place(Vector2.ZERO, 0.0)
	a.step(1.0, Vector2(0.0, 1.0), false)
	assert_almost_eq(a.position.z, AvatarController.WALK_SPEED, 0.001, "gehen")
	a.step(1.0, Vector2(0.0, 1.0), true)
	assert_almost_eq(
		a.position.z, AvatarController.WALK_SPEED + AvatarController.RUN_SPEED, 0.001, "rennen"
	)
	assert_eq(a.position.y, 0.0, "am Boden")
	a.free()


## The figure doesn't get into a building.
func test_avatar_blocked_by_lot() -> void:
	var a := AvatarController.new()
	var lots: Array[Rect2] = [Rect2(-5, 2, 10, 10)]
	a.setup(lots)
	a.place(Vector2.ZERO, 0.0)
	for _i: int in 20:
		a.step(DT, Vector2(0.0, 1.0), true)
	assert_true(a.position.z <= 2.0 - AvatarController.RADIUS + 0.001, "vor der Wand")
	a.place(Vector2(0, 5), 0.0)
	assert_false(
		Rect2(-5, 2, 10, 10).has_point(Vector2(a.position.x, a.position.z)), "hinausgeschoben"
	)
	a.free()


## The figure wears the server's profile and changes clothes on switching.
func test_avatar_shows_profile() -> void:
	var a := AvatarController.new()
	var lots: Array[Rect2] = []
	a.setup(lots, {"seed": 4})
	assert_eq(a.body.config.to_dict(), AvatarProfile.generate(4).to_dict(), "Start")
	a.show_profile(AvatarProfile.generate(9).to_dict())
	assert_eq(a.body.config.to_dict(), AvatarProfile.generate(9).to_dict(), "umgezogen")
	a.free()


## Getting in takes the nearest car that may be entered; a locked one only blocks the prompt.
func test_pick_prefers_enterable_cars() -> void:
	var kind := PlayerModeRules.Kind
	assert_eq(PlayerModeRules.pick(3.0, INF, 2.0, INF, 6.0), kind.OWN, "own nearer")
	assert_eq(PlayerModeRules.pick(1.0, INF, 2.0, INF, 6.0), kind.AI, "AI nearer")
	assert_eq(
		PlayerModeRules.pick(INF, 4.0, INF, 1.0, 6.0), kind.BORROWED, "locked nearer: still in"
	)
	assert_eq(PlayerModeRules.pick(INF, INF, INF, 1.0, 6.0), kind.LOCKED, "only locked")
	assert_eq(PlayerModeRules.pick(9.0, INF, 7.0, 8.0, 6.0), kind.NONE, "nothing in reach")
	assert_eq(PlayerModeRules.pick(2.0, INF, 2.0, INF, 6.0), kind.OWN, "tie: the own car")


func _assert_no_shared_keys(state: String, actions: Array[StringName]) -> void:
	var seen := {}
	for action: StringName in actions:
		for code: int in _keys(action):
			assert_false(
				seen.has(code),
				(
					"%s: key %s shared by %s and %s"
					% [state, OS.get_keycode_string(code), seen.get(code, &""), action]
				)
			)
			seen[code] = action


## No two actions in the same state share a key; Q/E look left/right in the car, F enters/exits.
func test_no_duplicate_keys_in_same_state() -> void:
	assert_eq(_keys(&"enter_car"), [KEY_F], "F enters and exits car")
	assert_eq(_keys(&"camera_orbit_left"), [KEY_Q], "Q looks left")
	assert_eq(_keys(&"camera_orbit_right"), [KEY_E], "E looks right")
	_assert_no_shared_keys(
		"drive",
		[
			&"car_forward",
			&"car_back",
			&"car_left",
			&"car_right",
			&"car_brake",
			&"camera_orbit_left",
			&"camera_orbit_right",
			&"enter_car",
			&"toggle_drive",
			&"car_horn",
			&"car_stereo",
			&"car_view",
			&"toggle_view",
			&"radio_prev",
			&"radio_next",
		]
	)
	_assert_no_shared_keys(
		"walk",
		[
			&"move_forward",
			&"move_back",
			&"move_left",
			&"move_right",
			&"avatar_run",
			&"jump",
			&"interact",
			&"toggle_drive",
			&"taxi_call",
			&"car_view",
			&"toggle_view",
			&"open_settings",
			&"chat_open",
			&"swim_dive",
		]
	)
	var cfg := ControlsSettings.new()
	cfg.pad_buttons = {JOY_BUTTON_Y: JOY_BUTTON_X, JOY_BUTTON_X: JOY_BUTTON_Y}
	var copy := ControlsSettings.new()
	var file := ConfigFile.new()
	cfg.write_to(file)
	copy.read_from(file)
	assert_eq(copy.pad_buttons, cfg.pad_buttons, "user pad bindings preserved")


func _road_quad(y0: float, y1: float) -> StreetMesher.Surface:
	var s := StreetMesher.Surface.new()
	s.verts = PackedVector3Array(
		[
			Vector3(-12, y0, -12),
			Vector3(12, y0, -12),
			Vector3(12, y1, 12),
			Vector3(-12, y1, 12),
		]
	)
	s.indices = PackedInt32Array([0, 1, 2, 0, 2, 3])
	return s


func _stacked_decks(y_lo: float, y_hi: float) -> StreetMesher.Surface:
	var s := StreetMesher.Surface.new()
	s.verts = PackedVector3Array(
		[
			Vector3(-12, y_lo, -12),
			Vector3(12, y_lo, -12),
			Vector3(12, y_lo, 12),
			Vector3(-12, y_lo, 12),
			Vector3(-12, y_hi, -12),
			Vector3(12, y_hi, -12),
			Vector3(12, y_hi, 12),
			Vector3(-12, y_hi, 12),
		]
	)
	s.indices = PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7])
	return s


func test_exit_height_on_bridge_ramp_parkhaus_tunnel_and_flat() -> void:
	var cases: Array = [
		["bridge", _road_quad(6.0, 6.0), 6.0],
		["ramp", _road_quad(2.0, 6.0), 4.0],
		["parkhaus", _stacked_decks(0.0, 3.5), 3.5],
		["tunnel", _road_quad(-4.0, -4.0), -4.0],
		["flat", _road_quad(0.0, 0.0), 0.0],
	]
	for entry: Array in cases:
		var road := RoadHeight.new()
		road.use_surfaces({"Asphalt": entry[1]}, GroundHeight.new())
		var a := AvatarController.new()
		a.setup([] as Array[Rect2])
		a.ground = AvatarSwim.ground_at.bind(road)
		a.place(Vector2.ZERO, 0.0, float(entry[2]))
		assert_almost_eq(a.position.y, float(entry[2]), 0.05, str(entry[0]))
		a.free()


func test_end_ride_keeps_vehicle_height_for_taxi_and_boat() -> void:
	var root := Node3D.new()
	var city := CityLife.new()
	city.road = RoadHeight.new()
	city.road.use_surfaces({"Asphalt": _road_quad(6.0, 6.0)}, GroundHeight.new())
	root.add_child(city)
	var cam := DebugCamera.new()
	root.add_child(cam)
	var drive := DriveController.new()
	root.add_child(drive)
	var modes := PlayerModeSwitch.new()
	root.add_child(modes)
	modes.setup(cam, city, drive)
	var ride := Node3D.new()
	ride.position = Vector3(0.0, 6.0, 0.0)
	var ride_cam := Camera3D.new()
	ride.add_child(ride_cam)
	root.add_child(ride)
	for as_mode: PlayerModeSwitch.Mode in [M.TAXI, M.BOOT]:
		modes.start_ride(ride, ride_cam, as_mode)
		modes.end_ride(Vector2.ZERO, 0.0)
		assert_almost_eq(modes.avatar.position.y, 6.0, 0.05, "mode %d keeps height" % int(as_mode))
	root.free()


## New game and loaded save: the game first sits the player in a car of the traffic, then puts
## them on foot at their door. That car must not stand in the doorway.
func test_put_on_foot_leaves_no_car_at_the_feet() -> void:
	var drive := DriveController.new()
	drive._city = CityLife.new()
	drive.car = PlayerCar.new()
	drive.car.position = Vector3(50, 0, 0)
	drive.bring(Vector2(5, 5), 0.0, false)
	assert_eq(drive.car.position, Vector3(50, 0, 0), "not taken along")
	assert_true(drive.vanishes, "gone after getting out")
	assert_eq(drive.number, -1)
	drive.vanishes = false
	drive.driving_own = true
	drive.bring(Vector2(5, 5), 0.0, false)
	assert_false(drive.vanishes, "the own car stays")
	drive.car.free()
	drive._city.free()
	drive.free()
