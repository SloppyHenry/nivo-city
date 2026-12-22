extends "res://tests/test_case.gd"
## Tests rund um traffic (zusammengelegt aus 2 Dateien).

# --- traffic_phase_model -------------------------------------------
# Tests for TrafficPhaseModel and Crosswalk.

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


# --- traffic_sync --------------------------------------------------
# Tests for the traffic sync: TrafficCodec, `verkehr` message, TrafficMirror gliding.


func test_codec_round_trip() -> void:
	var cars: Array = [[7, Vector3(123.45, 1.2, -400.0), PI / 2.0]]
	var people: Array = [[300, Vector2(-12.5, 88.0), PI, TrafficCodec.MOVING]]
	var data := TrafficCodec.pack(cars, people)
	assert_eq(data.size(), 1 + 2 + TrafficCodec.CAR_BYTES + 2 + TrafficCodec.PERSON_BYTES)
	var back := TrafficCodec.unpack(data)
	var car: Vector4 = back["autos"][7]
	assert_almost_eq(car.x, 123.45, 0.051)
	assert_almost_eq(car.y, 1.2, 0.011)
	assert_almost_eq(car.z, -400.0, 0.051)
	assert_almost_eq(car.w, PI / 2.0, TAU / 256.0)
	var person: Vector4 = back["leute"][300]
	assert_almost_eq(person.x, -12.5, 0.051)
	assert_almost_eq(person.y, 88.0, 0.051)
	assert_eq(int(person.w), TrafficCodec.MOVING)


## Far out on a big map (over 1 km) nothing is cut off; heights keep 2 cm.
func test_codec_reaches_beyond_one_kilometre() -> void:
	var cars: Array = [[3, Vector3(1826.3, 41.27, -1194.9), 0.0]]
	var people: Array = [[9, Vector2(-2500.0, 3000.0), 0.0, 0]]
	var back := TrafficCodec.unpack(TrafficCodec.pack(cars, people))
	var car: Vector4 = back["autos"][3]
	assert_almost_eq(car.x, 1826.3, 0.051)
	assert_almost_eq(car.z, -1194.9, 0.051)
	assert_almost_eq(car.y, 41.27, 0.011)
	var person: Vector4 = back["leute"][9]
	assert_almost_eq(person.x, -2500.0, 0.051)
	assert_almost_eq(person.y, 3000.0, 0.051)
	assert_eq(TrafficCodec.VERSION, 3)


## Version 3: car flags and the person's reaction byte travel; version 2 is still read.
func test_codec_carries_reactions_and_reads_version_two() -> void:
	var act := (3 | 5 << 5) << TrafficCodec.ACT_SHIFT
	var cars: Array = [[4, Vector3(1.0, 0.0, 2.0), 0.0, TrafficCodec.HONK | TrafficCodec.SIREN]]
	var people: Array = [[8, Vector2(3.0, 4.0), 0.0, TrafficCodec.MOVING | act]]
	var back := TrafficCodec.unpack(TrafficCodec.pack(cars, people))
	assert_eq(int(back["autoflags"][4]), TrafficCodec.HONK | TrafficCodec.SIREN)
	assert_eq(int((back["leute"][8] as Vector4).w), TrafficCodec.MOVING | act)
	# The same in the old layout: no byte for car flags and reactions.
	var old := PackedByteArray([TrafficCodec.OLD_VERSION, 1, 0, 4, 0, 10, 0, 20, 0, 0, 0, 0])
	old.append_array(PackedByteArray([1, 0, 8, 0, 30, 0, 40, 0, 0, TrafficCodec.MOVING]))
	var was := TrafficCodec.unpack(old)
	assert_almost_eq((was["autos"][4] as Vector4).z, 2.0, 0.051)
	assert_eq(int(was["autoflags"][4]), 0)
	assert_eq(int((was["leute"][8] as Vector4).w), TrafficCodec.MOVING)
	assert_true(TrafficCodec.unpack(PackedByteArray([4, 0, 0, 0, 0])).is_empty(), "version 4")


func test_codec_rejects_broken_data() -> void:
	assert_true(TrafficCodec.unpack(PackedByteArray([9, 0, 0, 0, 0])).is_empty())
	var data := TrafficCodec.pack([[1, Vector3.ZERO, 0.0]], [])
	assert_true(TrafficCodec.unpack(data.slice(0, data.size() - 3)).is_empty())


## Estimate from the traffic sync doc: 150 cars and 60 people fit well under the limit.
func test_full_message_size() -> void:
	var cars: Array = []
	for i: int in 150:
		cars.append([i, Vector3(i, 0.0, -i), 0.0])
	var people: Array = []
	for i: int in 60:
		people.append([i, Vector2(i, i), 0.0, 0])
	var text := TrafficCodec.to_text(TrafficCodec.pack(cars, people))
	var msg := GameMessage.traffic("gast", text)
	var wire := GameMessage.encode(msg)
	assert_false(wire.is_empty())
	assert_true(wire.length() < 3000, "Länge %d" % wire.length())
	assert_eq(GameMessage.decode(wire)["daten"], text)


func test_mirror_glides_between_states() -> void:
	var mirror := TrafficMirror.new()
	mirror.receive(TrafficCodec.to_text(TrafficCodec.pack([], [[0, Vector2.ZERO, 0.0, 0]])))
	assert_true(mirror.active)
	mirror._now = 0.5
	mirror.receive(TrafficCodec.to_text(TrafficCodec.pack([], [[0, Vector2(10, 0), 0.0, 0]])))
	var e: Dictionary = mirror._people[0]
	assert_almost_eq(float(e["span"]), 0.5, 0.001)
	e["age"] = 0.25
	assert_almost_eq(TrafficMirror._shown(e).x, 5.0, 0.05)
	mirror.free()


func test_car_gaps_rust_matches_gdscript() -> void:
	var pos := PackedVector2Array([Vector2(0, 0), Vector2(0, 10), Vector2(0.5, 30), Vector2(5, 3)])
	var up := Vector2(0, 1)
	var head := PackedVector2Array([up, up, up, Vector2(1, 0)])
	var extra := PackedVector2Array([Vector2(0, 16)])
	CarGaps.enabled = false
	var slow := CarGaps.all(pos, head, extra)
	CarGaps.enabled = true
	var fast := CarGaps.all(pos, head, extra)
	assert_almost_eq(slow[0], 10.0 - VehicleDriver.CAR_LENGTH, 0.001)
	assert_almost_eq(slow[1], 6.0 - VehicleDriver.CAR_LENGTH, 0.001, "Hindernis vor dem Vordermann")
	for i: int in pos.size():
		if is_inf(slow[i]):
			assert_true(is_inf(fast[i]), "Auto %d" % i)
		else:
			assert_almost_eq(fast[i], slow[i], 0.001, "Auto %d" % i)
