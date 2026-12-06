extends "res://tests/test_case.gd"
## Tests for TrafficLightController.

## Remaining green time a pedestrian signal needs to cross.
const NEED: float = 5.0
## Green wave offset, as set in the controller.
const WAVE: float = 4.0
## A tick that exceeds the first green phase and triggers the change.
const JUST_PAST_GREEN: float = 12.1


## Controller with fresh timing on the default city network.
func _controller() -> TrafficLightController:
	return TestRealCity.controller()


## First index at junction 0 with axis [axis] (0 = NS, 1 = EW).
func _first(axes: Array[int], ints: Array[int], axis: int) -> int:
	for k: int in axes.size():
		if ints[k] == 0 and axes[k] == axis:
			return k
	return -1


## One model per junction and one crosswalk per crossing.
func test_one_model_per_intersection() -> void:
	var c := _controller()
	var layout := TestRealCity.layout()
	assert_eq(c.intersection_count(), layout.intersection_count, "Ein Phasenmodell je Kreuzung")
	assert_eq(
		c.crosswalks.size(), TestRealCity.walks().crosswalks.size(), "Ein Crosswalk je Überweg"
	)
	c.free()


## The green wave starts every junction with a time offset.
func test_wave_offset() -> void:
	var c := _controller()
	assert_almost_eq(c.model(0).time, 0.0, 0.0001, "Kreuzung 0 startet bei 0")
	assert_almost_eq(c.model(1).time, WAVE, 0.0001, "Kreuzung 1 startet bei 4")
	c.free()


## The signal image of every vehicle signal follows the model of its junction.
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
		c.get_vehicle_signal(_first(layout.vehicle_axes, layout.vehicle_intersections, 0)),
		TrafficPhaseModel.Light.GREEN,
		"NS-Ampel Kreuzung 0 ist bei Zeit 0 grün"
	)
	assert_eq(
		c.get_vehicle_signal(_first(layout.vehicle_axes, layout.vehicle_intersections, 1)),
		TrafficPhaseModel.Light.RED,
		"EW-Ampel Kreuzung 0 ist bei Zeit 0 rot"
	)
	c.free()


## With NS green the NS street must not be crossed, the EW street may.
func test_pedestrians_wait_on_ns_green() -> void:
	var c := _controller()
	var axes: Array[int] = []
	var ints: Array[int] = []
	for cw: Crosswalk in c.crosswalks:
		axes.append(cw.road_axis)
		ints.append(cw.intersection)
	assert_false(c.can_pedestrian_start(_first(axes, ints, 0), NEED), "NS-Überweg bei 0 gesperrt")
	assert_true(c.can_pedestrian_start(_first(axes, ints, 1), NEED), "EW-Überweg bei 0 frei")
	c.free()


## A tick beyond the green time reports the phase change of junction 0.
func test_tick_emits_phase_changed() -> void:
	var c := _controller()
	var hits: Array[int] = []
	c.phase_changed.connect(func(i: int) -> void: hits.append(i))
	c.tick(JUST_PAST_GREEN)
	assert_true(hits.has(0), "Kreuzung 0 wechselt die Phase nach 12,1 s")
	c.free()
