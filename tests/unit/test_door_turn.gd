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
	assert_eq(float(part["cfg"]["wing"]), 1.4)


func test_wing_carries_figure_it_sweeps_over() -> void:
	# Figure at 1 m on polar angle 5°, the wing turns from 4° to 6°: pushed in front of it.
	var at := _polar(1.0, 5.0)
	var moved := at + RevolvingDoorBody.carry(at, 4.0, 6.0, 1.65)
	assert_true(_angle(moved) > 6.0 + 15.0, "vor dem Flügel: %.1f°" % _angle(moved))
	assert_true(absf(moved.length() - 1.0) < 0.01, "gleicher Abstand zur Achse")


func test_figure_stays_in_its_compartment() -> void:
	# Between the wings at 6° and 96°, close to the one ahead: held back, not pushed through.
	var at := _polar(1.0, 90.0)
	var moved := at + RevolvingDoorBody.carry(at, 4.0, 6.0, 1.65)
	assert_true(_angle(moved) > 6.0 and _angle(moved) < 96.0 - 15.0, "%.1f°" % _angle(moved))
	# On the axis there is no room between two wings: moved outward.
	var axis := _polar(0.1, 50.0)
	assert_true((axis + RevolvingDoorBody.carry(axis, 4.0, 6.0, 1.65)).length() > 0.5)


func test_wing_leaves_figure_mid_compartment_and_far_away() -> void:
	assert_eq(RevolvingDoorBody.carry(_polar(1.0, -40.0), 4.0, 6.0, 1.65), Vector3.ZERO)
	assert_eq(RevolvingDoorBody.carry(Vector3(3.0, 0.0, 0.0), 4.0, 6.0, 1.65), Vector3.ZERO)


## Door space point at distance [r] and polar angle [deg].
func _polar(r: float, deg: float) -> Vector3:
	return Basis(Vector3.UP, deg_to_rad(deg)) * Vector3(r, 0.0, 0.0)


func _angle(p: Vector3) -> float:
	return rad_to_deg(Vector2(p.x, -p.z).angle())


func test_drum_and_wing_bodies() -> void:
	var drum := RevolvingDoorBody.drum(1.75)
	var wings := RevolvingDoorBody.wings(1.65)
	assert_eq(drum.get_child_count(), RevolvingDoorBody.WALL_PIECES * 2)
	assert_eq(wings.get_child_count(), 4)
	# No drum wall across the way in and out (±z).
	for c: Node in drum.get_children():
		var p := (c as Node3D).position
		assert_true(absf(p.x) > absf(p.z), "Wandstück im Durchgang bei %s" % p)
	drum.free()
	wings.free()
