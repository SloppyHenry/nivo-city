extends "res://tests/test_case.gd"
## Tests rund um traffic (zusammengelegt aus 2 Dateien).

# --- traffic_light_controller --------------------------------------
# Tests for TrafficLightController.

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


# --- traffic_light_placement ---------------------------------------
# Alignment of the vehicle signals over all signal nodes of Neontal: pole at the
# sidewalk edge to the right of the incoming lane, arm across the incoming
# roadway, lights facing the traffic (measured on the real mesh, [AmpelCheck]).

const Check := preload("res://tests/helpers/ampel_check.gd")


## All signals that have [fault].
func _with_fault(fault: String) -> Array[int]:
	var graph := TestRealCity.graph()
	var layout := TestRealCity.layout()
	var out: Array[int] = []
	for k: int in layout.vehicle_count():
		if Check.faults(graph, layout, k).has(fault):
			out.append(k)
	return out


func test_every_signal_node_has_lights() -> void:
	var layout := TestRealCity.layout()
	assert_true(layout.vehicle_count() > 300, "Ampeln der Karte gefunden")


func test_arm_is_square_to_the_road() -> void:
	assert_eq(_with_fault("winkel"), [] as Array[int], "Ausleger 90° ± 5° zur Fahrbahn")


func test_lights_hang_over_incoming_lanes() -> void:
	assert_eq(_with_fault("licht_nicht_ueber_spur"), [] as Array[int], "Licht über Zufahrt")


func test_masts_stand_beside_the_road() -> void:
	assert_eq(_with_fault("mast_auf_fahrbahn"), [] as Array[int], "Mast neben der Fahrbahn")
	var graph := TestRealCity.graph()
	var on_road := Check.masts_on_any_road(graph, TestRealCity.layout())
	assert_eq(on_road.size(), 0, "kein Mast auf einer anderen Fahrbahn: %s" % on_road)


func test_lights_face_oncoming_traffic() -> void:
	assert_eq(_with_fault("blickrichtung"), [] as Array[int], "Schauseite zum Verkehr")


## Slanted junctions and junctions with more than four arms are included.
func test_map_covers_skewed_and_large_junctions() -> void:
	var layout := TestRealCity.layout()
	var arms := {}
	var skewed := 0
	for k: int in layout.vehicle_count():
		var n := layout.vehicle_intersections[k]
		arms[n] = int(arms.get(n, 0)) + 1
		var d := layout.vehicle_dirs[k]
		if absf(d.x) > 0.3 and absf(d.z) > 0.3:
			skewed += 1
	assert_true(skewed > 0, "schräge Arme geprüft")
	assert_true(arms.values().max() > 4, "Kreuzung mit mehr als vier Armen geprüft")


## Pole foot at the origin, lights at the end of an arm along +X.
func test_model_follows_mounting_rule() -> void:
	var foot := Check.mast_foot(TrafficLightAssets.housing_mesh("vehicle"))
	assert_true(foot.length() < 0.1, "Ursprung am Mastfuß: %s" % foot)
	for lamp: Vector3 in TrafficLightAssets.lamp_offsets("vehicle"):
		assert_true(lamp.x > 2.0 and absf(lamp.z) < 0.2, "Lampe entlang +X: %s" % lamp)
