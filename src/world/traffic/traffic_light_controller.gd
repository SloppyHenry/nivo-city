class_name TrafficLightController
extends Node
## Switches all lights of the city: one [TrafficPhaseModel] per junction with
## an offset (green wave of [constant WAVE_OFFSET] seconds per junction).
##
## This is the only interface for citizens and cars: they query light states
## and pedestrian signals here and notice phase changes via
## [signal phase_changed].

## Signal on a phase change of a junction (index of the junction).
signal phase_changed(intersection: int)

## Default light times, loaded if no timing is set.
const DEFAULT_TIMING: String = "res://resources/config/traffic_timing_default.tres"
## Offset per junction in seconds (green wave).
const WAVE_OFFSET: float = 4.0
## Crossings per junction (junction number = crossing index / this number).
const CROSSWALKS_PER_INTERSECTION: int = 4

## Light times of all junctions.
@export var timing: TrafficTiming
## Locations and axes of all lights, index-aligned with the network.
var layout: TrafficLayout
## Shared clock in seconds (multiplayer: the server clock); without it every light
## counts for itself.
var clock: Callable
## Crossings of the city ([GraphSidewalks]).
var crosswalks: Array[Crosswalk] = []
## Citizens in Rust ([NativeCrowd]): they occupy the crossings there instead of in [Crosswalk].
var crowd: RefCounted = null
## One phase model per junction.
var _models: Array[TrafficPhaseModel] = []


## Models from a finished layout ([GraphTrafficLayout]); the crossings
## are set by [CityLife] from the sidewalk graph.
func setup_layout(p_layout: TrafficLayout) -> void:
	if timing == null:
		timing = load(DEFAULT_TIMING) as TrafficTiming
		if timing == null:
			timing = TrafficTiming.new()
	layout = p_layout
	_models.clear()
	for i: int in layout.intersection_count:
		_models.append(TrafficPhaseModel.new(timing, float(i) * WAVE_OFFSET))
	crosswalks.clear()


## Keeps switching in the game.
func _process(delta: float) -> void:
	tick(delta)


## Advances all models and reports phase changes.
func tick(delta: float) -> void:
	var shared := clock.is_valid()
	var now: float = clock.call() if shared else 0.0
	for i: int in _models.size():
		var model_i := _models[i]
		var offset := float(i) * WAVE_OFFSET
		if model_i.sync_to(now + offset) if shared else model_i.advance(delta):
			phase_changed.emit(i)


## Cycle time per junction (for the Rust traffic, [method LaneSim.create_traffic]).
func cycle_times() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(_models.size())
	for i: int in _models.size():
		out[i] = _models[i].time
	return out


## Per crossing 1 if someone is on it (for the Rust traffic).
func occupied_crosswalks() -> PackedByteArray:
	if crowd != null:
		return crowd.call(&"occupied")
	var out := PackedByteArray()
	out.resize(crosswalks.size())
	for i: int in crosswalks.size():
		out[i] = int(crosswalks[i].is_occupied())
	return out


## The phase model of a junction.
func model(intersection: int) -> TrafficPhaseModel:
	return _models[intersection]


## Number of junctions.
func intersection_count() -> int:
	return _models.size()


## Light state of the arriving vehicle light [approach_id] (index in the layout).
func get_vehicle_signal(approach_id: int) -> TrafficPhaseModel.Light:
	var m: TrafficPhaseModel = _models[layout.vehicle_intersections[approach_id]]
	var axis: TrafficPhaseModel.Axis = layout.vehicle_axes[approach_id] as TrafficPhaseModel.Axis
	return m.vehicle_light(axis)


## Does a pedestrian signal let one cross the crossing [crossing_id] in [needed_seconds]?
func can_pedestrian_start(crossing_id: int, needed_seconds: float) -> bool:
	var cw: Crosswalk = crosswalks[crossing_id]
	var axis: TrafficPhaseModel.Axis = cw.road_axis as TrafficPhaseModel.Axis
	return _models[cw.intersection].can_pedestrian_start(axis, needed_seconds)


## Is the pedestrian signal [ped_id] lit (index in the layout)?
func ped_light_on(ped_id: int) -> bool:
	var m: TrafficPhaseModel = _models[layout.ped_intersections[ped_id]]
	return m.walk_light_on(layout.ped_road_axes[ped_id] as TrafficPhaseModel.Axis)


## Signal state of the pedestrian light [ped_id] (index in the layout).
func ped_walk_state(ped_id: int) -> TrafficPhaseModel.Walk:
	var m: TrafficPhaseModel = _models[layout.ped_intersections[ped_id]]
	return m.walk_state(layout.ped_road_axes[ped_id] as TrafficPhaseModel.Axis)
