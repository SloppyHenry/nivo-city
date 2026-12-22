extends "res://tests/test_case.gd"
## Punching and shoving does not get in the way of anything else ([PlayerStrike]).

const BLOWS: Array[StringName] = [&"avatar_punch", &"avatar_shove"]
## The triggers mean something else in the car, in build mode and in the bird's-eye camera.
const ELSEWHERE: Array[StringName] = [
	&"car_forward", &"car_back", &"camera_zoom_in", &"camera_zoom_out"
]


func test_no_other_action_on_foot_uses_the_same_input() -> void:
	for blow: StringName in BLOWS:
		for event: InputEvent in InputMap.action_get_events(blow):
			for action: StringName in InputMap.get_actions():
				if action in BLOWS or action in ELSEWHERE:
					continue
				assert_false(InputMap.event_is_action(event, action), "%s = %s" % [blow, action])


func test_only_on_foot_outdoors_and_with_free_hands() -> void:
	var modes := PlayerModeSwitch.new()
	var strike := PlayerStrike.new(modes, null, null)
	assert_false(strike.ready_to_strike(), "in the car there is no figure")
	var av := AvatarController.new()
	modes.add_child(av)
	av.setup([] as Array[Rect2])
	modes.avatar = av
	av.set_process_unhandled_input(true)
	assert_true(strike.ready_to_strike(), "on foot")
	modes.indoors = true
	assert_false(strike.start(PlayerStrike.PUNCH), "indoors (furnishing uses the mouse)")
	modes.indoors = false
	av.set_process_unhandled_input(false)
	assert_false(strike.ready_to_strike(), "shop or workshop open")
	av.set_process_unhandled_input(true)
	modes.process_mode = Node.PROCESS_MODE_DISABLED
	assert_false(strike.ready_to_strike(), "build mode")
	modes.process_mode = Node.PROCESS_MODE_INHERIT
	assert_true(strike.start(PlayerStrike.SHOVE))
	assert_false(strike.start(PlayerStrike.SHOVE), "one blow at a time")
	strike.free()
	modes.free()


func test_a_held_trigger_strikes_once() -> void:
	var strike := PlayerStrike.new(null, null, null)
	var results: Array[bool] = []
	for value: float in [0.8, 0.9, 1.0, 0.0, 0.9]:
		var event := InputEventJoypadMotion.new()
		event.axis = JOY_AXIS_TRIGGER_RIGHT
		event.axis_value = value
		strike._input(event)
		results.append(strike._fresh)
	assert_eq(results, [true, false, false, false, true] as Array[bool])
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	strike._input(click)
	assert_true(strike._fresh)
	strike.free()
