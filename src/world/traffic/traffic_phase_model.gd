class_name TrafficPhaseModel
extends RefCounted
## Reine Ampellogik einer Kreuzung (ohne Nodes, damit frei testbar).
##
## Phasenfolge: NS_GREEN → NS_YELLOW → ALL_RED_A → EW_GREEN → EW_YELLOW →
## ALL_RED_B. Fußgänger:innen queren die NS-Straße, solange EW Grün hat, und
## die EW-Straße, solange NS Grün hat.

## Zwei Achsen je Kreuzung ([GraphTrafficLayout] teilt die Arme zu).
enum Axis { NS, EW }
## Phasen eines vollen Zyklus.
enum Phase { NS_GREEN, NS_YELLOW, ALL_RED_A, EW_GREEN, EW_YELLOW, ALL_RED_B }
## Ampelbild für Fahrzeuge.
enum Light { RED, YELLOW, GREEN }
## Signalbild für Fußgänger:innen.
enum Walk { DONT_WALK, WALK, FLASHING }

## An- und Ausphase eines Blinkens (Blinkfrequenz mal 2).
const BLINK_HALVES: float = 2.0

## Ampelzeiten dieser Kreuzung.
var timing: TrafficTiming
## Zeit im Zyklus (0 … [method TrafficTiming.cycle_length]).
var time: float = 0.0


## Modell mit Ampelzeiten; [offset] wird in den Zyklus gewickelt.
func _init(p_timing: TrafficTiming = null, offset: float = 0.0) -> void:
	timing = p_timing if p_timing != null else TrafficTiming.new()
	time = fposmod(offset, timing.cycle_length())


## Schaltet weiter; true bedeutet Phasenwechsel.
func advance(delta: float) -> bool:
	var old: Phase = phase()
	time = fposmod(time + delta, timing.cycle_length())
	return phase() != old


## Stellt die Zeit im Zyklus auf [param at]; true bedeutet Phasenwechsel.
func sync_to(at: float) -> bool:
	var old: Phase = phase()
	time = fposmod(at, timing.cycle_length())
	return phase() != old


## Aktuelle Phase des Zyklus.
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


## Vergangene Zeit innerhalb der aktuellen Phase.
func time_in_phase() -> float:
	var t: float = _time_in_half()
	var step: int = _step(t)
	if step == 0:
		return t
	if step == 1:
		return t - timing.green
	return t - timing.green - timing.yellow


## Ampelbild der Achse [axis] für Fahrzeuge.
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


## Wer die Straße [road_axis] quert, braucht Grün der Querachse.
static func green_axis_for_crossing(road_axis: Axis) -> Axis:
	return Axis.EW if road_axis == Axis.NS else Axis.NS


## Restzeit der Fußgänger-Grünphase für die Straße [road_axis].
func walk_remaining(road_axis: Axis) -> float:
	var g: Axis = green_axis_for_crossing(road_axis)
	if vehicle_light(g) == Light.GREEN:
		return timing.green - time_in_phase()
	return 0.0


## Signalbild der Fußgängerampel für die Straße [road_axis].
func walk_state(road_axis: Axis) -> Walk:
	var rest: float = walk_remaining(road_axis)
	if rest <= 0.0:
		return Walk.DONT_WALK
	if rest > timing.pedestrian_flash:
		return Walk.WALK
	return Walk.FLASHING


## Leuchtet das Fußgängersignal (im Blinken im Wechsel).
func walk_light_on(road_axis: Axis) -> bool:
	var state: Walk = walk_state(road_axis)
	if state == Walk.WALK:
		return true
	if state == Walk.DONT_WALK:
		return false
	var cycles: float = walk_remaining(road_axis) * timing.flash_rate * BLINK_HALVES
	return int(cycles) % 2 == 0


## Kann ein Fußgängersignal die Straße in [needed_seconds] Sekunden schaffen?
func can_pedestrian_start(road_axis: Axis, needed_seconds: float) -> bool:
	if walk_state(road_axis) != Walk.WALK:
		return false
	return walk_remaining(road_axis) >= needed_seconds


## Länge einer Zyklushälfte (Grün, Gelb und All-rot einer Achse).
func _half() -> float:
	return timing.green + timing.yellow + timing.all_red


## Zeit innerhalb der laufenden Zyklushälfte.
func _time_in_half() -> float:
	var half: float = _half()
	return time if time < half else time - half


## Phase innerhalb der Hälfte: 0 = Grün, 1 = Gelb, 2 = All-rot.
func _step(t: float) -> int:
	if t < timing.green:
		return 0
	if t < timing.green + timing.yellow:
		return 1
	return 2
