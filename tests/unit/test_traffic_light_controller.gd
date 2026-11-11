extends "res://tests/test_case.gd"
## Tests für TrafficLightController.

## Restgrünzeit, die ein Fußgängersignal zum Queren braucht.
const NEED: float = 5.0
## Versatz der grünen Welle, wie im Controller gesetzt.
const WAVE: float = 4.0
## Ein Tick, der die erste Grünphase überschreitet und den Wechsel auslöst.
const JUST_PAST_GREEN: float = 12.1


## Controller mit frischem Timing auf dem Standard-Stadtnetz.
func _controller() -> TrafficLightController:
	var c := TrafficLightController.new()
	c.timing = TrafficTiming.new()
	c.setup(RoadNetwork.build(CityConfig.new()))
	return c


## Je Kreuzung ein Modell und je Überweg ein Crosswalk.
func test_one_model_per_intersection() -> void:
	var net := RoadNetwork.build(CityConfig.new())
	var c := _controller()
	assert_eq(
		c.intersection_count(),
		net.intersections.size(),
		"Ein Phasenmodell je Kreuzung"
	)
	assert_eq(c.crosswalks.size(), net.crosswalks.size(), "Ein Crosswalk je Überweg")
	c.free()


## Die grüne Welle startet jede Kreuzung zeitversetzt.
func test_wave_offset() -> void:
	var c := _controller()
	assert_almost_eq(c.model(0).time, 0.0, 0.0001, "Kreuzung 0 startet bei 0")
	assert_almost_eq(c.model(1).time, WAVE, 0.0001, "Kreuzung 1 startet bei 4")
	c.free()


## Das Ampelbild jeder Fahrzeugampel folgt dem Modell ihrer Kreuzung.
func test_vehicle_signal_matches_model() -> void:
	var c := _controller()
	var layout: TrafficLayout = c.layout
	for k: int in layout.vehicle_intersections.size():
		var i: int = layout.vehicle_intersections[k]
		var axis: TrafficPhaseModel.Axis = layout.vehicle_axes[k] as TrafficPhaseModel.Axis
		assert_eq(
			c.get_vehicle_signal(k),
			c.model(i).vehicle_light(axis),
			"Ampelbild folgt dem Kreuzungsmodell"
		)
	assert_eq(
		c.get_vehicle_signal(0),
		TrafficPhaseModel.Light.GREEN,
		"NS-Ampel Kreuzung 0 ist bei Zeit 0 grün"
	)
	assert_eq(
		c.get_vehicle_signal(2),
		TrafficPhaseModel.Light.RED,
		"EW-Ampel Kreuzung 0 ist bei Zeit 0 rot"
	)
	c.free()


## Bei NS-Grün darf die NS-Straße nicht gequert werden, die EW-Straße wohl.
func test_pedestrians_wait_on_ns_green() -> void:
	var c := _controller()
	assert_false(c.can_pedestrian_start(0, NEED), "NS-Überweg bei Zeit 0 gesperrt")
	assert_true(c.can_pedestrian_start(1, NEED), "EW-Überweg bei Zeit 0 frei")
	c.free()


## Ein Tick über die Grünzeit hinaus meldet den Phasenwechsel von Kreuzung 0.
func test_tick_emits_phase_changed() -> void:
	var c := _controller()
	var hits: Array[int] = []
	c.phase_changed.connect(func(i: int) -> void: hits.append(i))
	c.tick(JUST_PAST_GREEN)
	assert_true(hits.has(0), "Kreuzung 0 wechselt die Phase nach 12,1 s")
	c.free()
