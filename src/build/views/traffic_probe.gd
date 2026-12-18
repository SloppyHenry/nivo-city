class_name TrafficProbe
extends RefCounted
## Short trial run of the traffic on the current street plan, in the background: its own
## lane network, lights and Rust traffic ([code]TrafficSimNative[/code]) built from the plan,
## [constant SIM_SECONDS] simulated seconds, no effect on the map or the editor's city.
## Result: per [StreetGraph] edge the mean slowness of the cars seen on it
## (0 = at the speed limit, 1 = standing), -1 where no car came by.

const SIM_SECONDS := 240.0
const DT := 0.25
const SAMPLE_EVERY := 4
const SEED := 4711
## Upper bound of cars (lane length decides below it).
const MAX_CARS := 400

## Share of the run done (0…1), written by the worker.
var progress := 0.0
var cancelled := false
var error := ""
var graph: StreetGraph
var load := PackedFloat32Array()
var cars := 0
## Wall time of the whole run in ms.
var ms := 0.0
var _task := -1
var _stop := false


func running() -> bool:
	return _task >= 0


func start(plan: StreetPlanData) -> void:
	shutdown()
	progress = 0.0
	cancelled = false
	error = ""
	_stop = false
	_task = WorkerThreadPool.add_task(_run.bind(plan), false, "Verkehrsprobe")


## Asks the worker to stop; [method poll] then reports it as cancelled.
func cancel() -> void:
	_stop = true


## True once when the run ended (finished, cancelled or failed).
func poll() -> bool:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return false
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	return true


func shutdown() -> void:
	if _task < 0:
		return
	_stop = true
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1


func _run(plan: StreetPlanData) -> void:
	var t0 := Time.get_ticks_usec()
	var g := StreetGraph.build(plan)
	var layout := GraphTrafficLayout.build(g, plan)
	var walks := GraphSidewalks.build(g, layout)
	var lanes := LaneNet.build(g, plan, layout, walks.crossings)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var router := LaneRouter.create(lanes, rng)
	var ctrl := TrafficLightController.new()
	ctrl.setup_layout(layout)
	var sim: RefCounted = null
	if lanes.pieces.is_empty():
		error = "Keine Fahrspuren auf der Karte"
	else:
		sim = LaneSim.create_traffic(router, ctrl, rng)
		if sim == null:
			error = "Verkehrssimulation (Rust) nicht verfügbar"
	if sim != null:
		var n := VehicleTraffic.count_for_lanes(lanes.lane_length(), MAX_CARS, 1.0)
		sim.call(&"spawn", n, 1)
		cars = int(sim.call(&"count"))
		load = _drive(sim, ctrl, lanes, g, walks.crosswalks.size())
		graph = g
	ctrl.free()
	ms = float(Time.get_ticks_usec() - t0) / 1000.0


## Runs the steps and returns the load per edge of [param g].
func _drive(
	sim: RefCounted, ctrl: TrafficLightController, lanes: LaneNet, g: StreetGraph, walks: int
) -> PackedFloat32Array:
	var cw := PackedByteArray()
	cw.resize(walks)
	var lv := PackedByteArray()
	lv.resize(cars)  # ActivityLevel.FULL for every car
	var slow := PackedFloat64Array()
	slow.resize(lanes.pieces.size())
	var seen := PackedFloat64Array()
	seen.resize(lanes.pieces.size())
	var steps := int(SIM_SECONDS / DT)
	for s: int in steps:
		if _stop:
			cancelled = true
			break
		ctrl.tick(DT)
		sim.call(&"step", DT, ctrl.cycle_times(), cw, lv, PackedVector2Array(), s * 250)
		if s % SAMPLE_EVERY == 0:
			_sample(sim.call(&"lane_state"), lanes, slow, seen)
		progress = float(s + 1) / float(steps)
	return _per_edge(lanes, g, slow, seen)


## Adds the slowness of every car to its lane (turn paths count for the lane they leave).
func _sample(
	st: PackedFloat64Array, lanes: LaneNet, slow: PackedFloat64Array, seen: PackedFloat64Array
) -> void:
	for k: int in range(0, st.size() - 2, 3):
		var p := int(st[k])
		if p < 0 or p >= lanes.pieces.size():
			continue
		var piece := lanes.pieces[p]
		if piece.kind != LaneNet.Kind.LANE and piece.src >= 0:
			p = piece.src
			piece = lanes.pieces[p]
		slow[p] += 1.0 - clampf(st[k + 2] / maxf(piece.speed, 0.1), 0.0, 1.0)
		seen[p] += 1.0


func _per_edge(
	lanes: LaneNet, g: StreetGraph, slow: PackedFloat64Array, seen: PackedFloat64Array
) -> PackedFloat32Array:
	var sum := PackedFloat64Array()
	sum.resize(g.edges.size())
	var cnt := PackedFloat64Array()
	cnt.resize(g.edges.size())
	for p: int in lanes.pieces.size():
		var e := lanes.pieces[p].edge
		if e >= 0 and e < g.edges.size() and lanes.pieces[p].kind == LaneNet.Kind.LANE:
			sum[e] += slow[p]
			cnt[e] += seen[p]
	var out := PackedFloat32Array()
	out.resize(g.edges.size())
	for e: int in g.edges.size():
		out[e] = float(sum[e] / cnt[e]) if cnt[e] > 0.0 else -1.0
	return out
