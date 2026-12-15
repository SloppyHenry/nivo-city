extends "res://tests/test_case.gd"
## Pure functions of the gamepad path (dead zone, tool cycle).


func test_deadzone_ignores_small_values() -> void:
	assert_eq(BuildPad.axis_value(0.0), 0.0)
	assert_eq(BuildPad.axis_value(0.19), 0.0)
	assert_eq(BuildPad.axis_value(-0.2), 0.0)


func test_deadzone_scales_remainder() -> void:
	assert_almost_eq(BuildPad.axis_value(1.0), 1.0)
	assert_almost_eq(BuildPad.axis_value(-1.0), -1.0)
	assert_almost_eq(BuildPad.axis_value(0.6), 0.5)
	assert_almost_eq(BuildPad.axis_value(-0.6), -0.5)


func test_tool_cycle_uses_dock_order() -> void:
	var disabled := {}
	assert_eq(BuildPad.next_tool(&"select", 1, disabled), &"start")
	assert_eq(BuildPad.next_tool(&"start", -1, disabled), &"select")
	assert_eq(BuildPad.next_tool(&"demolish", 1, disabled), &"select")


func test_tool_cycle_skips_disabled() -> void:
	var disabled := {&"start": true, &"stop": true, &"street": true, &"district": true}
	assert_eq(BuildPad.next_tool(&"select", 1, disabled), &"house")
	assert_eq(BuildPad.next_tool(&"select", -1, disabled), &"demolish")


func test_to_window_keeps_viewport_position_headless() -> void:
	var p := Vector2(320.0, 180.0)
	assert_eq(PadMath.to_window(p, Vector2(640.0, 360.0)), p)
	assert_eq(PadMath.to_window(p, Vector2.ZERO), p)
