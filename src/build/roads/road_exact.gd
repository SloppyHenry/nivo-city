class_name RoadExact
extends RefCounted
## Stage 3 of the street editor: once the editor rests, the whole network is built once in
## the background and replaces exactly the cells whose geometry differs from the fast
## partial rebuilds ([RoadRebuild]). The cells then equal a full build by construction, so
## saving, checks and play see the exact state. A pass started before a newer change is
## dropped when it ends.

## Rest after the last change before a pass starts (ms).
const REST_MS := 400.0
const LABEL := "Strassen-Vollaufbau"


## One background pass: plan, snapshot of the cells, result.
class Pass:
	extends RefCounted
	var plan: StreetPlanData
	var ground: GroundHeight
	var stamp := 0
	var task := -1
	## Cell -> {label -> surface} as displayed when the pass started.
	var cells := {}
	## Cells to replace: cell -> {label -> surface} (empty = erase the cell).
	var diff := {}
	var ms := 0.0

	func done() -> bool:
		return task < 0 or WorkerThreadPool.is_task_completed(task)

	func wait() -> void:
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
			task = -1


## A pass is owed (a change since the last exact state).
var owed := false
## Duration of the last pass in the background and the number of replaced cells.
var last_ms := 0.0
var last_cells := 0
## Tiles the last inserted pass changed.
var tiles: Array = []
var _since := 0
var _pass: Pass


## A change happened: an exact pass is owed once the editor rests again.
func want() -> void:
	owed = true
	_since = Time.get_ticks_msec()


## The owed pass starts without waiting for a rest (loading).
func at_once() -> void:
	_since = -int(REST_MS)


func busy() -> bool:
	return owed or _pass != null


## Every frame. Starts a pass when owed and the editor ([param editor_busy]) rests, inserts
## a finished one. Returns true when a pass was inserted ([member tiles]).
## [param force] waits and finishes everything right away.
func poll(
	store: RoadStore,
	plan: StreetPlanData,
	ground: GroundHeight,
	stamp: int,
	editor_busy: bool,
	force: bool = false
) -> bool:
	if _pass != null:
		if not (force or _pass.done()):
			return false
		_pass.wait()
		var p := _pass
		_pass = null
		if p.stamp == stamp:
			tiles = _apply(store, p)
			return true
	if not owed or editor_busy:
		return false
	if not force and Time.get_ticks_msec() - _since < REST_MS:
		return false
	owed = false
	_pass = _start(store, plan, ground, stamp)
	return poll(store, plan, ground, stamp, editor_busy, true) if force else false


## Waits for a running pass and drops it (quit, scene change).
func abandon() -> void:
	if _pass != null:
		_pass.wait()
	_pass = null
	owed = false


static func _start(
	store: RoadStore, plan: StreetPlanData, ground: GroundHeight, stamp: int
) -> Pass:
	var p := Pass.new()
	p.plan = plan
	p.ground = ground
	p.stamp = stamp
	for c: Vector2i in store.cells:
		p.cells[c] = (store.cells[c] as Dictionary).duplicate()
	p.task = WorkerThreadPool.add_task(run.bind(p), false, LABEL)
	return p


## Full build of the pass plan and the cells that differ from the snapshot.
static func run(p: Pass) -> void:
	var t0 := Time.get_ticks_usec()
	var full := RoadSurfaces.build_plan(p.plan, p.ground)
	var parts := {}
	for label: String in full:
		var split := SurfaceCells.split(full[label], RoadStore.CELL)
		for c: Vector2i in split:
			if (split[c] as StreetMesher.Surface).tris == 0:
				continue
			if not parts.has(c):
				parts[c] = {}
			(parts[c] as Dictionary)[label] = split[c]
	for c: Vector2i in parts:
		if not RoadCellCompare.same(parts[c], p.cells.get(c, {})):
			p.diff[c] = parts[c]
	for c: Vector2i in p.cells:
		if not parts.has(c) and not RoadCellCompare.same({}, p.cells[c]):
			p.diff[c] = {}
	p.ms = float(Time.get_ticks_usec() - t0) / 1000.0


func _apply(store: RoadStore, p: Pass) -> Array:
	var touched := {}
	for c: Vector2i in p.diff:
		var bucket: Dictionary = p.diff[c]
		if bucket.is_empty():
			store.cells.erase(c)
		else:
			store.cells[c] = bucket
		touched[RoadStore.tile_of_cell(c)] = true
	store.flush(touched.keys())
	last_ms = p.ms
	last_cells = p.diff.size()
	return touched.keys()
