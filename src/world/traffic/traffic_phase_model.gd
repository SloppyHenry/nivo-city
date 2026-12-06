class_name TrafficPhaseModel
extends RefCounted
## Pure traffic light logic of a junction (without nodes, so freely testable).
##
## Phase order: NS_GREEN → NS_YELLOW → ALL_RED_A → EW_GREEN → EW_YELLOW →
## ALL_RED_B. Pedestrians cross the NS street while EW has green, and
## the EW street while NS has green.

## Two axes per junction ([GraphTrafficLayout] assigns the arms).
enum Axis { NS, EW }
## Phases of a full cycle.
enum Phase { NS_GREEN, NS_YELLOW, ALL_RED_A, EW_GREEN, EW_YELLOW, ALL_RED_B }
## Signal for vehicles.
enum Light { RED, YELLOW, GREEN }
## Signal for pedestrians.
enum Walk { DONT_WALK, WALK, FLASHING }

## On and off phase of a blink (blink frequency times 2).
const BLINK_HALVES: float = 2.0

## Signal timings of this junction.
var timing: TrafficTiming
## Time in the cycle (0 … [method TrafficTiming.cycle_length]).
var time: float = 0.0


## Model with signal timings; [offset] is wrapped into the cycle.
func _init(p_timing: TrafficTiming = null, offset: float = 0.0) -> void:
	timing = p_timing if p_timing != null else TrafficTiming.new()
	time = fposmod(offset, timing.cycle_length())


## Schaltet weiter; true bedeutet Phasenwechsel.
func advance(delta: float) -> bool:
	var old: Phase = phase()
	time = fposmod(time + delta, timing.cycle_length())
	return phase() != old


## Sets the time in the cycle to [param at]; true means a phase change.
func sync_to(at: float) -> bool:
	var old: Phase = phase()
	time = fposmod(at, timing.cycle_length())
	return phase() != old


## Current phase of the cycle.
func phase() -> Phase:
	var step: int = _step(_time_in_half())
	if time < _half():
		if step == 0:
			return Phase.NS_GREEN
		if step == 1:
			return Phase.NS_YELLOW
		return Phase.ALL_RED_A
	if step == 0:
		return Phase.EW_GREEN
	if step == 1:
		return Phase.EW_YELLOW
	return Phase.ALL_RED_B


## Time elapsed within the current phase.
func time_in_phase() -> float:
	var t: float = _time_in_half()
	var step: int = _step(t)
	if step == 0:
		return t
	if step == 1:
		return t - timing.green
	return t - timing.green - timing.yellow


## Signal of axis [axis] for vehicles.
func vehicle_light(axis: Axis) -> Light:
	var p: Phase = phase()
	if axis == Axis.NS:
		if p == Phase.NS_GREEN:
			return Light.GREEN
		if p == Phase.NS_YELLOW:
			return Light.YELLOW
		return Light.RED
	if p == Phase.EW_GREEN:
		return Light.GREEN
	if p == Phase.EW_YELLOW:
		return Light.YELLOW
	return Light.RED


## Whoever crosses street [road_axis] needs green on the cross axis.
static func green_axis_for_crossing(road_axis: Axis) -> Axis:
	return Axis.EW if road_axis == Axis.NS else Axis.NS


## Remaining time of the pedestrian green phase for street [road_axis].
func walk_remaining(road_axis: Axis) -> float:
	var g: Axis = green_axis_for_crossing(road_axis)
	if vehicle_light(g) == Light.GREEN:
		return timing.green - time_in_phase()
	return 0.0


## Signal of the pedestrian light for street [road_axis].
func walk_state(road_axis: Axis) -> Walk:
	var rest: float = walk_remaining(road_axis)
	if rest <= 0.0:
		return Walk.DONT_WALK
	if rest > timing.pedestrian_flash:
		return Walk.WALK
	return Walk.FLASHING


## Is the pedestrian signal lit (alternating while blinking).
func walk_light_on(road_axis: Axis) -> bool:
	var state: Walk = walk_state(road_axis)
	if state == Walk.WALK:
		return true
	if state == Walk.DONT_WALK:
		return false
	var cycles: float = walk_remaining(road_axis) * timing.flash_rate * BLINK_HALVES
	return int(cycles) % 2 == 0


## Can a pedestrian signal make it across the street in [needed_seconds] seconds?
func can_pedestrian_start(road_axis: Axis, needed_seconds: float) -> bool:
	if walk_state(road_axis) != Walk.WALK:
		return false
	return walk_remaining(road_axis) >= needed_seconds


## Length of one cycle half (green, yellow and all-red of one axis).
func _half() -> float:
	return timing.green + timing.yellow + timing.all_red


## Time within the running cycle half.
func _time_in_half() -> float:
	var half: float = _half()
	return time if time < half else time - half


## Phase within the half: 0 = green, 1 = yellow, 2 = all-red.
func _step(t: float) -> int:
	if t < timing.green:
		return 0
	if t < timing.green + timing.yellow:
		return 1
	return 2
