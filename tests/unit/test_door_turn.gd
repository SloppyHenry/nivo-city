extends "res://tests/test_case.gd"
## Revolving door turning ([DoorTurn]) and the wing parts of a real skyscraper.

const CFG := {"speed": 36.0, "radius": 2.5, "after": 3.0, "snap": 45.0}


func test_still_while_nobody_is_near() -> void:
	var t := DoorTurn.new(CFG)
	assert_true(not t.step(10.0, 0.0, 0.1))
	assert_eq(t.angle, 0.0)


func test_turns_near_and_runs_on() -> void:
	var t := DoorTurn.new(CFG)
	assert_true(t.step(1.0, 0.0, 0.5))
	assert_true(absf(t.angle - 18.0) < 0.001)
	assert_true(t.step(10.0, 2.0, 0.5), "Nachlauf")
	assert_true(absf(t.angle - 36.0) < 0.001)


func test_stops_on_snap_angle() -> void:
	var t := DoorTurn.new(CFG)
	t.step(1.0, 0.0, 0.5)  # 18°
	t.step(10.0, 3.5, 0.5)  # run-on over: up to 36°, below the 45° stop
	t.step(10.0, 4.0, 0.5)  # would be 54°, stops at 45°
	assert_true(absf(t.angle - 45.0) < 0.001, "%.2f" % t.angle)
	assert_true(not t.step(10.0, 5.0, 0.5))


func test_skyscraper_has_wing_part() -> void:
	var part: Variant = RevolvingDoors.parts("wolkenkratzer/wk_nadel")
	assert_true(part != null)
	var xf: Transform3D = part["xf"]
	assert_true(absf(xf.origin.z + 13.5) < 0.01, "Tür bei z %.2f" % xf.origin.z)
	assert_eq(float(part["cfg"]["snap"]), 45.0)
	assert_eq(RevolvingDoors.parts("haeuser/stadthaus_laden"), null)
