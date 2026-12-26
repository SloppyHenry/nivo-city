class_name RoadEditor
extends RefCounted
## Road building on the map data: runs a change, records it in [BuildHistory],
## rebuilds the affected part of the network ([RoadRebuild]) and reports the tiles.
## [MapData] stays the source of truth; the street plan is re-read from it.
##
## Three stages: 1. immediately visible (a new street as [RoadProvisional], otherwise the
## cells along the line), 2. the partial rebuild including the junction surroundings in the
## background, inserted on the next [method process], 3. once the editor rests, one full
## build that swaps only the cells differing from the partial preview ([RoadExact]).

## The network was rebuilt: touched tiles and changed lines (xz).
signal rebuilt(tiles: Array, lines: Array)

## Time budget for the step-by-step insertion per frame in ms.
const STEP_MS := 8.0
## Cells per batch when rebuilding after a terrain change (near ones first, the rest follows).
const BATCH := 120

var map: MapData
## true while the first terrain sync still needs to be saved.
var cache_wanted := false
var history: BuildHistory
var store: RoadStore
var provisional: RoadProvisional
var ground := GroundHeight.new()
## Terrain the street heights follow (inactive = flat; stored profiles still count).
var follow := TerrainFollow.new()
## Number of terrain changes (the lane network must be rebuilt when playing).
var terrain_edits := 0
## Duration of the last plan build in ms.
var t_plan := 0.0
var plan: StreetPlanData
var rebuild := RoadRebuild.new()
## Exact full build at rest (stage 3).
var exact := RoadExact.new()
## Number of changes since loading (the lane network must be rebuilt when playing).
var edits := 0
## Time from the last change to the visible result in ms (stage 1).
var last_ms := 0.0
## Time until the final mesh in ms (stage 2, after [method process]).
var final_ms := 0.0

var _job: RoadRebuild.Job
var _job_lines: Array = []
## Cells of later batches not built yet, sorted by distance.
var _rest: Array = []
var _t_click := 0


func setup(m: MapData, h: BuildHistory, s: RoadStore, prov: RoadProvisional = null) -> void:
	map = m
	history = h
	store = s
	provisional = prov
	_make_plan()


## Runs [op] (changes [map], returns {"lines": [...]} or empty) with a history entry.
func apply(label: String, op: Callable) -> Dictionary:
	var before := MapState.capture(map)
	var res: Dictionary = op.call()
	if res.is_empty():
		MapState.restore(map, before)
		return {}
	history.record(label, before, MapState.capture(map))
	edits += 1
	refresh(res["lines"], res.get("spots", []), res.get("add", []), res.get("erase", []))
	return res


## Applies [state] (undo/redo) and rebuilds the difference.
func restore(state: Dictionary) -> void:
	if state.is_empty():
		return
	var current := MapState.capture(map)
	MapState.restore(map, state)
	edits += 1
	refresh(RoadDiff.lines(current, state), [], [])


## Stage 1 and start of stage 2 for the changed [lines].
func refresh(lines: Array, spots: Array = [], added: Array = [], erased: Array = []) -> void:
	_t_click = Time.get_ticks_usec()
	_finish_current()
	_make_plan()
	var all := RoadRebuild.dirty_cells(lines, spots)
	var fast := provisional != null and not (added.is_empty() and erased.is_empty())
	if fast:
		_quick_visual(added, erased)
	else:
		var quick := RoadRebuild.dirty_cells(lines, [], true)
		var touched := rebuild.run(store, plan, ground, quick)
		rebuilt.emit(touched, lines)
		for c: Vector2i in quick:
			all.erase(c)
	last_ms = float(Time.get_ticks_usec() - _t_click) / 1000.0
	_job = rebuild.start(plan, ground, all)
	_job_lines = lines
	exact.want()


## Street plan from the map, heights from the terrain.
func _make_plan() -> void:
	var t0 := Time.get_ticks_usec()
	plan = MapPlan.to_plan(map, ground)
	if follow != null:
		follow.apply(plan)
	t_plan = float(Time.get_ticks_usec() - t0) / 1000.0


## Revision for the lane network: changes on street and on terrain changes.
func life_stamp() -> int:
	return edits + terrain_edits


## Terrain changed: recomputes the plan; rebuilds the [param quick_n] cells with changed height
## closest to [param near] right away, the rest in batches in the background (near ones first).
func terrain_changed(near: Vector2, quick_n: int, area: Rect2) -> void:
	_t_click = Time.get_ticks_usec()
	_finish_current()
	terrain_edits += 1
	var old := plan
	_make_plan()
	if edits == 0 and terrain_edits == 1 and _restore_cached():
		return
	exact.want()
	if edits == 0 and terrain_edits == 1:
		exact.at_once()  # the loading map: one full build, the partial ones would be replaced
		return
	var all := TerrainQueue.changed_cells(old, plan, area)
	for c: Vector2i in _rest:
		all[c] = true
	_rest = []
	var quick := TerrainQueue.nearest(all, near, quick_n)
	if not quick.is_empty():
		rebuilt.emit(rebuild.run(store, plan, ground, quick), [])
	for c: Vector2i in quick:
		all.erase(c)
	last_ms = float(Time.get_ticks_usec() - _t_click) / 1000.0
	_rest = TerrainQueue.sorted(all, near)
	_job_lines = []
	_next_batch()


## First terrain sync of a map: finished streets from [TerrainRoadCache].
func _restore_cached() -> bool:
	var tiles := TerrainRoadCache.restore(store, map)
	if tiles.is_empty():
		cache_wanted = true
		return false
	_rest = []
	rebuilt.emit(tiles, [])
	return true


## Writes the cache after the first sync (nothing left open).
func save_cache_if_wanted() -> void:
	if cache_wanted and edits == 0 and terrain_edits == 1 and not is_busy():
		cache_wanted = false
		TerrainRoadCache.save(store, map)


## Next batch of [member _rest] cells as a background rebuild.
func _next_batch() -> void:
	if _rest.is_empty():
		return
	var batch := {}
	for c: Vector2i in _rest.slice(0, BATCH):
		batch[c] = true
	_rest = _rest.slice(BATCH)
	_job = rebuild.start(plan, ground, batch)


## Inserts only the running rebuild right away (later batches stay in [member _rest]).
func _finish_current() -> void:
	if _job == null:
		return
	rebuild.step(store, _job, INF)
	var touched := _job.touched.keys()
	_job = null
	if provisional != null:
		provisional.clear()
	rebuilt.emit(touched, _job_lines)


## Call every frame: inserts a finished background rebuild in steps of
## [constant STEP_MS] per frame ([force]: waits for everything and inserts it right away).
func process(force: bool = false) -> void:
	while _job != null and (force or _job.is_done()):
		if not rebuild.step(store, _job, INF if force else STEP_MS):
			return
		var touched := _job.touched.keys()
		_job = null
		if provisional != null:
			provisional.clear()
		_next_batch()
		if _job == null:
			final_ms = float(Time.get_ticks_usec() - _t_click) / 1000.0
		rebuilt.emit(touched, _job_lines)
		if not force:
			return
	var busy := _job != null or not _rest.is_empty()
	if exact.poll(store, plan, ground, life_stamp(), busy, force):
		rebuilt.emit(exact.tiles, [])


## Shutdown: waits for the running background rebuild without inserting it.
func shutdown() -> void:
	rebuild.abandon(_job)
	_job = null
	_rest = []
	exact.abandon()


func is_busy() -> bool:
	return _job != null or exact.busy()


## Stage 1 without rebuild: cuts out old surfaces, shows new lines as an instant preview.
func _quick_visual(added: Array, erased: Array) -> void:
	if not erased.is_empty():
		var polys: Array = []
		for d: Dictionary in erased:
			polys.append_array(RoadStore.footprint(d["line"], d["cls"]))
		if not polys.is_empty():
			store.erase_footprints(polys)
	if not added.is_empty():
		provisional.show_polys(added, store.materials, ground)
