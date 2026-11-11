extends "res://tests/test_case.gd"
## Tests für TrafficPhaseModel und Crosswalk.

## Standard-Zyklusdauer (2 · (12 + 2.5 + 2)).
const CYCLE: float = 33.0
## Zeit mitten in der EW-Grünphase (15 + 1.6).
const EW_GREEN_TIME: float = 20.0
## Zeit gegen Ende der EW-Grünphase (Rest 3.0 s → Blinken).
const FLASH_TIME: float = 25.5
## Restliche Grünzeit bei EW_GREEN_TIME für die NS-Straße.
const NS_REMAINING: float = 8.5
## Toleranz für Zeitvergleiche.
const EPS: float = 0.001
## Fläche eines Überwegs: Mittelpunkt (0, 0), Größe 8 × 2.4.
const AREA := Rect2(Vector2(-4.0, -1.2), Vector2(8.0, 2.4))


## Modell mit Standardzeiten, auf die Zykluszeit [t] gesetzt.
func _model(t: float) -> TrafficPhaseModel:
	return TrafficPhaseModel.new(TrafficTiming.new(), t)


## Der Zyklus besteht aus zwei Hälften.
func test_cycle_length() -> void:
	assert_almost_eq(TrafficTiming.new().cycle_length(), CYCLE, EPS, "Zyklus 33 s")


## Die Phasenfolge läuft in beiden Hälften sauber durch.
func test_phase_sequence() -> void:
	assert_eq(_model(0.0).phase(), TrafficPhaseModel.Phase.NS_GREEN, "Start NS Grün")
	assert_eq(_model(12.5).phase(), TrafficPhaseModel.Phase.NS_YELLOW, "NS Gelb")
	assert_eq(_model(15.0).phase(), TrafficPhaseModel.Phase.ALL_RED_A, "All-rot A")
	assert_eq(_model(16.6).phase(), TrafficPhaseModel.Phase.EW_GREEN, "EW Grün")
	assert_eq(_model(29.0).phase(), TrafficPhaseModel.Phase.EW_YELLOW, "EW Gelb")
	assert_eq(_model(31.5).phase(), TrafficPhaseModel.Phase.ALL_RED_B, "All-rot B")


## Die Fahrzeugampeln schalten achsenweise.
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


## Wer die NS-Straße quert, hat während EW Grün frei.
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


## Die letzten vier Sekunden der Grünphase blinken.
func test_flashing_last_four_seconds() -> void:
	var model: TrafficPhaseModel = _model(FLASH_TIME)
	assert_eq(
		model.walk_state(TrafficPhaseModel.Axis.NS),
		TrafficPhaseModel.Walk.FLASHING,
		"Bblinken am Ende der Grünphase."
	)


## Start nur, wenn die Restzeit für den Weg reicht.
func test_can_start_needs_enough_time() -> void:
	var cross: TrafficPhaseModel = _model(EW_GREEN_TIME)
	assert_true(
		cross.can_pedestrian_start(TrafficPhaseModel.Axis.NS, 6.0),
		"6 s passen in 8.5 s Rest."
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


## advance meldet nur den Phasenwechsel.
func test_advance_reports_phase_change() -> void:
	var model: TrafficPhaseModel = _model(11.9)
	assert_false(model.advance(0.05), "Innerhalb der Phase kein Wechsel.")
	assert_true(model.advance(0.1), "Übergang in die Gelbphase.")
	assert_eq(model.phase(), TrafficPhaseModel.Phase.NS_YELLOW, "NS Gelb")


## Der Versatz wird in den Zyklus gewickelt.
func test_offset_wraps() -> void:
	var model: TrafficPhaseModel = _model(CYCLE + 1.0)
	assert_eq(model.phase(), TrafficPhaseModel.Phase.NS_GREEN, "Nach dem Wickeln NS Grün")
	assert_almost_eq(model.time, 1.0, EPS, "Zeit 1.0 im Zyklus")


## Belegung und Fläche des Überwegs.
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
