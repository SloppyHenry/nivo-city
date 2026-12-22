extends "res://tests/test_case.gd"
## Jumping on foot: Space / pad A as the input action `jump`, only from the ground, a short arc
## of the visible body, a landing; not while sitting.

const DT := 1.0 / 60.0


func test_jump_action_has_space_and_pad_a() -> void:
	assert_true(InputMap.has_action(&"jump"), "jump action registered")
	var keys: Array[int] = []
	var buttons: Array[int] = []
	for e: InputEvent in InputMap.action_get_events(&"jump"):
		if e is InputEventKey:
			keys.append(int((e as InputEventKey).physical_keycode))
		elif e is InputEventJoypadButton:
			buttons.append(int((e as InputEventJoypadButton).button_index))
	assert_true(KEY_SPACE in keys, "Space jumps")
	assert_true(JOY_BUTTON_A in buttons, "pad A jumps")
	for e: InputEvent in InputMap.action_get_events(&"avatar_run"):
		if e is InputEventJoypadButton:
			assert_false((e as InputEventJoypadButton).button_index == JOY_BUTTON_A, "A no runner")


func test_arc_goes_up_and_lands() -> void:
	var j := AvatarJump.new()
	assert_true(j.grounded())
	assert_true(j.start(true), "from the ground")
	assert_false(j.start(true), "no second jump in the air")
	var peak := 0.0
	var landed := false
	for i: int in 120:
		landed = j.step(DT)
		peak = maxf(peak, j.height)
		if landed:
			break
	assert_true(landed, "comes down within two seconds")
	assert_true(peak > 0.4 and peak < 0.8, "about half a metre high: %.2f" % peak)
	assert_eq(j.height, 0.0)
	assert_false(j.start(true), "short rest after landing")
	for i: int in 20:
		j.step(DT)
	assert_true(j.start(true), "then again")


func test_not_allowed_stays_on_the_ground() -> void:
	var j := AvatarJump.new()
	assert_false(j.start(false))
	assert_false(j.step(DT))
	assert_eq(j.height, 0.0)


func test_figure_lifts_its_body_and_not_while_sitting() -> void:
	var a := AvatarController.new()
	a.setup([] as Array[Rect2])
	assert_true(a.try_jump(), "standing figure jumps")
	for i: int in 10:
		a._air(DT)
	assert_true(a.body.position.y > 0.1, "body above the ground: %.2f" % a.body.position.y)
	assert_almost_eq(a.position.y, 0.0, 1e-4, "the figure itself stays on the ground")
	for i: int in 120:
		a._air(DT)
	assert_almost_eq(a.body.position.y, 0.0, 1e-4, "landed")
	for i: int in 20:
		a._air(DT)
	a.body.motion.set_sitting(true)
	if a.body.motion.is_sitting():
		assert_false(a.try_jump(), "no jump from the chair")
	a.free()
