extends "res://tests/test_case.gd"
## Tests for TrafficPhaseModel and Crosswalk.

## Standard-Zyklusdauer (2 · (12 + 2.5 + 2)).
const CYCLE: float = 33.0
## Time in the middle of the EW green phase (15 + 1.6).
const EW_GREEN_TIME: float = 20.0
## Time near the end of the EW green phase (3.0 s left → blinking).
const FLASH_TIME: float = 25.5
## Remaining green time at EW_GREEN_TIME for the NS street.
const NS_REMAINING: float = 8.5
## Tolerance for time comparisons.
const EPS: float = 0.001
## Area of a crossing: center (0, 0), size 8 × 2.4.
const AREA := Rect2(Vector2(-4.0, -1.2), Vector2(8.0, 2.4))


## Model with default times, set to cycle time [t].
func _model(t: float) -> TrafficPhaseModel:
	return TrafficPhaseModel.new(TrafficTiming.new(), t)


## The cycle consists of two halves.
func test_cycle_length() -> void:
	assert_almost_eq(TrafficTiming.new().cycle_length(), CYCLE, EPS, "Zyklus 33 s")


## The phase sequence runs through cleanly in both halves.
func test_phase_sequence() -> void:
	assert_eq(_model(0.0).phase(), TrafficPhaseModel.Phase.NS_GREEN, "Start NS Grün")
	assert_eq(_model(12.5).phase(), TrafficPhaseModel.Phase.NS_YELLOW, "NS Gelb")
	assert_eq(_model(15.0).phase(), TrafficPhaseModel.Phase.ALL_RED_A, "All-rot A")
	assert_eq(_model(16.6).phase(), TrafficPhaseModel.Phase.EW_GREEN, "EW Grün")
	assert_eq(_model(29.0).phase(), TrafficPhaseModel.Phase.EW_YELLOW, "EW Gelb")
	assert_eq(_model(31.5).phase(), TrafficPhaseModel.Phase.ALL_RED_B, "All-rot B")


## The vehicle signals switch axis by axis.
func test_vehicle_lights() -> void:
	var early: TrafficPhaseModel = _model(1.0)
	assert_eq(early.vehicle_light(TrafficPhaseModel.Axis.NS), TrafficPhaseModel.Light.GREEN)
	assert_eq(early.vehicle_light(TrafficPhaseModel.Axis.EW), TrafficPhaseModel.Light.RED)
	var yellow: TrafficPhaseModel = _model(13.0)
	assert_eq(
		yellow.vehicle_light(TrafficPhaseModel.Axis.NS),
		TrafficPhaseModel.Light.YELLOW,
		"NS Gelb um 13 s"
	)
	assert_eq(
		yellow.vehicle_light(TrafficPhaseModel.Axis.EW),
		TrafficPhaseModel.Light.RED,
		"EW Rot um 13 s"
	)
	var cross: TrafficPhaseModel = _model(EW_GREEN_TIME)
	assert_eq(
		cross.vehicle_light(TrafficPhaseModel.Axis.NS),
		TrafficPhaseModel.Light.RED,
		"NS Rot um 20 s"
	)
	assert_eq(
		cross.vehicle_light(TrafficPhaseModel.Axis.EW),
		TrafficPhaseModel.Light.GREEN,
		"EW Grün um 20 s"
	)


## Whoever crosses the NS street is free to go while EW is green.
func test_pedestrians_cross_ns_road_on_ew_green() -> void:
	var model: TrafficPhaseModel = _model(EW_GREEN_TIME)
	assert_eq(
		model.walk_state(TrafficPhaseModel.Axis.NS),
		TrafficPhaseModel.Walk.WALK,
		"NS-Straße bei EW Grün begehbar."
	)
	assert_eq(
		model.walk_state(TrafficPhaseModel.Axis.EW),
		TrafficPhaseModel.Walk.DONT_WALK,
		"EW-Straße bei EW Grün gesperrt."
	)
	assert_almost_eq(
		model.walk_remaining(TrafficPhaseModel.Axis.NS),
		NS_REMAINING,
		EPS,
		"Restliche Grünzeit 8.5 s."
	)


## The last four seconds of the green phase blink.
func test_flashing_last_four_seconds() -> void:
	var model: TrafficPhaseModel = _model(FLASH_TIME)
	assert_eq(
		model.walk_state(TrafficPhaseModel.Axis.NS),
		TrafficPhaseModel.Walk.FLASHING,
		"Bblinken am Ende der Grünphase."
	)


## Start only if the remaining time is enough for the way.
func test_can_start_needs_enough_time() -> void:
	var cross: TrafficPhaseModel = _model(EW_GREEN_TIME)
	assert_true(
		cross.can_pedestrian_start(TrafficPhaseModel.Axis.NS, 6.0), "6 s passen in 8.5 s Rest."
	)
	assert_false(
		cross.can_pedestrian_start(TrafficPhaseModel.Axis.NS, 9.0),
		"9 s passen nicht in 8.5 s Rest."
	)
	var ns_green: TrafficPhaseModel = _model(1.0)
	assert_false(
		ns_green.can_pedestrian_start(TrafficPhaseModel.Axis.NS, 1.0),
		"NS-Straße bei NS Grün gesperrt."
	)


## advance only reports the phase change.
func test_advance_reports_phase_change() -> void:
	var model: TrafficPhaseModel = _model(11.9)
	assert_false(model.advance(0.05), "Innerhalb der Phase kein Wechsel.")
	assert_true(model.advance(0.1), "Übergang in die Gelbphase.")
	assert_eq(model.phase(), TrafficPhaseModel.Phase.NS_YELLOW, "NS Gelb")


## The offset is wrapped into the cycle.
func test_offset_wraps() -> void:
	var model: TrafficPhaseModel = _model(CYCLE + 1.0)
	assert_eq(model.phase(), TrafficPhaseModel.Phase.NS_GREEN, "Nach dem Wickeln NS Grün")
	assert_almost_eq(model.time, 1.0, EPS, "Zeit 1.0 im Zyklus")


## Occupancy and area of the crossing.
func test_crosswalk_occupancy() -> void:
	var cw := Crosswalk.new(7, AREA, TrafficPhaseModel.Axis.NS, 3)
	assert_eq(cw.id, 7, "Kennnummer 7")
	assert_eq(cw.intersection, 3, "Kreuzung 3")
	assert_eq(cw.road_axis, TrafficPhaseModel.Axis.NS, "Achse NS")
	assert_false(cw.is_occupied(), "Anfangs frei.")
	cw.enter(1)
	cw.enter(2)
	assert_true(cw.is_occupied(), "Belegt.")
	assert_eq(cw.occupant_count(), 2, "Zwei Personen.")
	cw.leave(1)
	assert_true(cw.is_occupied(), "Eine Person bleibt.")
	cw.leave(2)
	assert_false(cw.is_occupied(), "Wieder frei.")
	assert_true(cw.contains(Vector2(1.0, 0.5)), "Punkt liegt auf der Fläche.")
	assert_false(cw.contains(Vector2(9.0, 0.0)), "Punkt liegt außerhalb.")
