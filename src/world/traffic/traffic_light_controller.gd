class_name TrafficLightController
extends Node
## Schaltet alle Ampeln der Stadt: je Kreuzung ein [TrafficPhaseModel] mit
## Versatz (grüne Welle von [constant WAVE_OFFSET] Sekunden pro Kreuzung).
##
## Dies ist die einzige Schnittstelle für Bürger:innen und Autos: Sie fragen
## hier Ampelbilder und Fußgängersignale ab und merken Phasenwechsel über
## [signal phase_changed].

## Signal bei Phasenwechsel einer Kreuzung (Index der Kreuzung).
signal phase_changed(intersection: int)

## Standard-Ampelzeiten, geladen falls kein Timing gesetzt ist.
const DEFAULT_TIMING: String = "res://resources/config/traffic_timing_default.tres"
## Versatz pro Kreuzung in Sekunden (grüne Welle).
const WAVE_OFFSET: float = 4.0
## Überwege je Kreuzung (Kreuzungsnummer = Überweg-Index / diese Zahl).
const CROSSWALKS_PER_INTERSECTION: int = 4

## Ampelzeiten aller Kreuzungen.
@export var timing: TrafficTiming
## Standorte und Achsen aller Ampeln, indexgleich mit dem Netz.
var layout: TrafficLayout
## Gemeinsame Uhr in Sekunden (Mehrspieler: die Server-Uhr); ohne sie zählt jede Ampel
## selbst.
var clock: Callable
## Überwege der Stadt ([GraphSidewalks]).
var crosswalks: Array[Crosswalk] = []
## Bürger:innen in Rust ([NativeCrowd]): belegen die Überwege dort statt in [Crosswalk].
var crowd: RefCounted = null
## Ein Phasenmodell je Kreuzung.
var _models: Array[TrafficPhaseModel] = []


## Modelle aus einem fertigen Layout ([GraphTrafficLayout]); die Überwege
## setzt [CityLife] aus dem Gehweg-Graphen.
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


## Schaltet im Spiel weiter.
func _process(delta: float) -> void:
	tick(delta)


## Schaltet alle Modelle weiter und meldet Phasenwechsel.
func tick(delta: float) -> void:
	var shared := clock.is_valid()
	var now: float = clock.call() if shared else 0.0
	for i: int in _models.size():
		var model_i := _models[i]
		var offset := float(i) * WAVE_OFFSET
		if model_i.sync_to(now + offset) if shared else model_i.advance(delta):
			phase_changed.emit(i)


## Zykluszeit je Kreuzung (für den Rust-Verkehr, [method LaneSim.create_traffic]).
func cycle_times() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(_models.size())
	for i: int in _models.size():
		out[i] = _models[i].time
	return out


## Je Überweg 1, wenn jemand darauf ist (für den Rust-Verkehr).
func occupied_crosswalks() -> PackedByteArray:
	if crowd != null:
		return crowd.call(&"occupied")
	var out := PackedByteArray()
	out.resize(crosswalks.size())
	for i: int in crosswalks.size():
		out[i] = int(crosswalks[i].is_occupied())
	return out


## Das Phasenmodell einer Kreuzung.
func model(intersection: int) -> TrafficPhaseModel:
	return _models[intersection]


## Anzahl der Kreuzungen.
func intersection_count() -> int:
	return _models.size()


## Ampelbild der ankommenden Fahrzeugampel [approach_id] (Index im Layout).
func get_vehicle_signal(approach_id: int) -> TrafficPhaseModel.Light:
	var m: TrafficPhaseModel = _models[layout.vehicle_intersections[approach_id]]
	var axis: TrafficPhaseModel.Axis = layout.vehicle_axes[approach_id] as TrafficPhaseModel.Axis
	return m.vehicle_light(axis)


## Quert ein Fußgängersignal den Überweg [crossing_id] in [needed_seconds]?
func can_pedestrian_start(crossing_id: int, needed_seconds: float) -> bool:
	var cw: Crosswalk = crosswalks[crossing_id]
	var axis: TrafficPhaseModel.Axis = cw.road_axis as TrafficPhaseModel.Axis
	return _models[cw.intersection].can_pedestrian_start(axis, needed_seconds)


## Leuchtet das Fußgängersignal [ped_id] (Index im Layout)?
func ped_light_on(ped_id: int) -> bool:
	var m: TrafficPhaseModel = _models[layout.ped_intersections[ped_id]]
	return m.walk_light_on(layout.ped_road_axes[ped_id] as TrafficPhaseModel.Axis)


## Signalbild der Fußgängerampel [ped_id] (Index im Layout).
func ped_walk_state(ped_id: int) -> TrafficPhaseModel.Walk:
	var m: TrafficPhaseModel = _models[layout.ped_intersections[ped_id]]
	return m.walk_state(layout.ped_road_axes[ped_id] as TrafficPhaseModel.Axis)
