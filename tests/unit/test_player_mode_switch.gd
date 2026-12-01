extends "res://tests/test_case.gd"
## Tests für den Moduswechsel Vogel / Zu Fuß / Auto und die Spielfigur.

const M := PlayerModeSwitch.Mode
const W := PlayerModeSwitch.Wish
const DT: float = 0.1


## G schaltet Vogel ↔ Zu Fuß und holt aus dem Auto in den Vogel.
func test_walk_toggle() -> void:
	assert_eq(PlayerModeSwitch.next(M.VOGEL, W.WALK, false), M.FUSS, "Vogel → Fuß")
	assert_eq(PlayerModeSwitch.next(M.FUSS, W.WALK, false), M.VOGEL, "Fuß → Vogel")
	assert_eq(PlayerModeSwitch.next(M.AUTO, W.WALK, false), M.VOGEL, "Auto → Vogel")


## C/E steigt nur mit Auto in Reichweite ein; Aussteigen führt zu Fuß.
func test_car_enter_exit() -> void:
	assert_eq(PlayerModeSwitch.next(M.FUSS, W.CAR, true), M.AUTO, "einsteigen")
	assert_eq(PlayerModeSwitch.next(M.FUSS, W.CAR, false), M.FUSS, "kein Auto nah")
	assert_eq(PlayerModeSwitch.next(M.AUTO, W.CAR, false), M.FUSS, "aussteigen")
	assert_eq(PlayerModeSwitch.next(M.VOGEL, W.CAR, false), M.AUTO, "Vogel: Bildmitte")


## Moduswechsel und Einstellungen teilen keine Taste mit der Kamera.
func test_mode_keys_leave_camera_alone() -> void:
	var camera := {}
	for action: StringName in InputMap.get_actions():
		if str(action).begins_with("camera_"):
			for code: int in _keys(action):
				camera[code] = action
	assert_true(camera.has(KEY_V), "V kippt die Kamera")
	for action: StringName in [&"toggle_walk", &"toggle_drive", &"open_settings"]:
		for code: int in _keys(action):
			assert_false(camera.has(code), "%s: %s" % [action, OS.get_keycode_string(code)])


func _keys(action: StringName) -> Array[int]:
	var codes: Array[int] = []
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			codes.append((event as InputEventKey).physical_keycode)
	return codes


## Esc führt aus jedem Modus in den Vogel.
func test_bird_from_all() -> void:
	for m: PlayerModeSwitch.Mode in [M.VOGEL, M.FUSS, M.AUTO]:
		assert_eq(PlayerModeSwitch.next(m, W.BIRD, true), M.VOGEL, "Vogel")


## Nächstes Auto in Reichweite.
func test_nearest() -> void:
	var pts: Array[Vector2] = [Vector2(20, 0), Vector2(3, 1)]
	assert_eq(PlayerModeSwitch.nearest(pts, Vector2.ZERO, 6.0), 1, "nah")
	assert_eq(PlayerModeSwitch.nearest(pts, Vector2(100, 100), 6.0), -1, "keins")


## Die Figur läuft vorwärts, rennt schneller und bleibt am Boden.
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


## Die Figur kommt nicht in ein Gebäude.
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


## Die Figur trägt das Profil des Servers und zieht sich beim Wechsel um.
func test_avatar_shows_profile() -> void:
	var a := AvatarController.new()
	var lots: Array[Rect2] = []
	a.setup(lots, {"seed": 4})
	assert_eq(a.body.config.to_dict(), AvatarProfile.generate(4).to_dict(), "Start")
	a.show_profile(AvatarProfile.generate(9).to_dict())
	assert_eq(a.body.config.to_dict(), AvatarProfile.generate(9).to_dict(), "umgezogen")
	a.free()
