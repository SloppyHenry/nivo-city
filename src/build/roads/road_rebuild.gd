class_name RoadRebuild
extends RefCounted
## Partial street rebuild: the changed cells are grouped into windows
## (at most [constant CHUNK] × [constant CHUNK] cells); each window is built from a
## partial plan with a rim (in parallel on the [WorkerThreadPool]), clipped to the window
## and inserted into the [RoadStore].

## Zellen je Fensterkante.
const CHUNK := 2
## Rim of the partial plan around the window in m (larger than junction cutbacks and stubs).
const RIM := 24.0
## Swept meshing: parts are meshed only this far around the window (m).
const FOCUS_RIM := 2.0
## Extent of the changed area around a line or around ends/junctions in m.
const REACH_LINE := 14.0
const REACH_SPOT := 26.0
## Tiles per call when inserting the tile meshes step by step.
const FLUSH_STEP := 4

var last_ms := 0.0
var last_windows := 0
var last_cells := 0
## Timings of the last run in ms: build (parallel), insert, tile meshes.
var t_build := 0.0
var t_replace := 0.0
var t_flush := 0.0
## Duration per window of the last run in ms.
var win_ms: Array[float] = []


## Cells touched by a change: a strip along the lines ([constant REACH_LINE])
## and a radius around the [spots] (ends, junctions: [constant REACH_SPOT]).
static func dirty_cells(lines: Array, spots: Array = [], line_only: bool = false) -> Dictionary:
	var out := {}
	for line: PackedVector2Array in lines:
		for i: int in line.size():
			var a := line[i]
			var b := line[i + 1] if i + 1 < line.size() else line[i]
			var steps := maxi(1, ceili(a.distance_to(b) / 8.0))
			for k: int in steps + 1:
				_mark(out, a.lerp(b, float(k) / float(steps)), REACH_LINE)
		if spots.is_empty() and not line_only:
			_mark(out, line[0], REACH_SPOT)
			_mark(out, line[line.size() - 1], REACH_SPOT)
	if not line_only:
		for p: Vector2 in spots:
			_mark(out, p, REACH_SPOT)
	return out


static func _mark(out: Dictionary, p: Vector2, reach: float) -> void:
	var lo := RoadStore.cell_of(p - Vector2(reach, reach))
	var hi := RoadStore.cell_of(p + Vector2(reach, reach))
	for cx: int in range(lo.x, hi.x + 1):
		for cz: int in range(lo.y, hi.y + 1):
			out[Vector2i(cx, cz)] = true


## Groups cells into window rectangles (aligned to cells).
static func windows(cells: Dictionary) -> Array[Rect2]:
	var groups := {}
	for c: Vector2i in cells:
		var g := Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))
		if not groups.has(g):
			groups[g] = Rect2i(c, Vector2i.ONE)
		else:
			groups[g] = (groups[g] as Rect2i).expand(c).expand(c + Vector2i.ONE)
	var out: Array[Rect2] = []
	for g: Vector2i in groups:
		var r: Rect2i = groups[g]
		out.append(Rect2(Vector2(r.position) * RoadStore.CELL, Vector2(r.size) * RoadStore.CELL))
	return out


## The cells of window [param rect].
static func cells_of(rect: Rect2) -> Dictionary:
	var out := {}
	var lo := Vector2i((rect.position / RoadStore.CELL).round())
	var hi := Vector2i((rect.end / RoadStore.CELL).round())
	for x: int in range(lo.x, hi.x):
		for z: int in range(lo.y, hi.y):
			out[Vector2i(x, z)] = true
	return out


## Surface of a window: partial plan, graph, all surfaces, clipped to [rect].
static func build_window(
	plan: StreetPlanData, ground: GroundHeight, rect: Rect2, rim: float = RIM
) -> Dictionary:
	var sub := RoadSubPlan.make(plan, rect, rim)
	var focus := rect.grow(FOCUS_RIM) if StreetSweep.wanted() else Rect2()
	var surfs := RoadSurfaces.build_plan(sub, ground, focus)
	var out := {}
	for label: String in surfs:
		var part := SurfaceCells.to_rect(surfs[label], rect)
		if part.tris > 0:
			out[label] = part
	return out


## Ein laufender Teil-Neubau: Fenster, Ergebnisse, Gruppen-Aufgabe, Startzeit.
class Job:
	extends RefCounted
	var wins: Array[Rect2] = []
	var results: Array = []
	var times: Array[float] = []
	var task := -1
	var t0 := 0
	var cells := 0
	## Progress of the step-by-step insertion ([method RoadRebuild.step]).
	var next := 0
	var flushed := 0
	var touched := {}
	var t_replace := 0

	func is_done() -> bool:
		return task < 0 or WorkerThreadPool.is_group_task_completed(task)


## Starts building all windows for [dirty] (set of cells) in the background.
func start(plan: StreetPlanData, ground: GroundHeight, dirty: Dictionary) -> Job:
	var j := Job.new()
	j.t0 = Time.get_ticks_usec()
	j.wins = windows(dirty)
	j.cells = dirty.size()
	j.results.resize(j.wins.size())
	j.times.resize(j.wins.size())
	if j.wins.is_empty():
		return j
	var work := func(i: int) -> void:
		var w0 := Time.get_ticks_usec()
		j.results[i] = build_window(plan, ground, j.wins[i])
		j.times[i] = float(Time.get_ticks_usec() - w0) / 1000.0
	j.task = WorkerThreadPool.add_group_task(work, j.wins.size(), -1, true, "Strassen-Neubau")
	return j


## Waits for [job], inserts the results into [store]; returns the touched tiles.
func finish(store: RoadStore, job: Job) -> Array:
	while not step(store, job, INF):
		pass
	return job.touched.keys()


## Inserts finished windows of [job] bit by bit (at most [param budget_ms] per call),
## then the tile meshes. true once everything is inserted ([code]job.touched[/code] is valid then).
func step(store: RoadStore, job: Job, budget_ms: float) -> bool:
	if job.task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(job.task)
		job.task = -1
		job.t_replace = Time.get_ticks_usec()
	var t0 := Time.get_ticks_usec()
	while job.next < job.wins.size():
		for t: Vector2i in store.replace_rect(job.wins[job.next], job.results[job.next]):
			job.touched[t] = true
		job.next += 1
		if float(Time.get_ticks_usec() - t0) / 1000.0 >= budget_ms:
			return false
	var keys := job.touched.keys()
	while job.flushed < keys.size():
		store.flush(keys.slice(job.flushed, job.flushed + FLUSH_STEP))
		job.flushed += FLUSH_STEP
		if float(Time.get_ticks_usec() - t0) / 1000.0 >= budget_ms:
			return false
	win_ms = job.times
	t_build = float(job.t_replace - job.t0) / 1000.0
	t_replace = float(Time.get_ticks_usec() - job.t_replace) / 1000.0
	t_flush = 0.0
	last_windows = job.wins.size()
	last_cells = job.cells
	last_ms = float(Time.get_ticks_usec() - job.t0) / 1000.0
	return true


## Waits for [job] and discards the results (quit, scene change).
func abandon(job: Job) -> void:
	if job != null and job.task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(job.task)
		job.task = -1


## Drops the results of [param job] once it has ended ([param wait]: waits for that); true then.
func forget(wait: bool, job: Job) -> bool:
	if not wait and not job.is_done():
		return false
	abandon(job)
	return true


## Builds and inserts right away (blocks until done).
func run(store: RoadStore, plan: StreetPlanData, ground: GroundHeight, dirty: Dictionary) -> Array:
	return finish(store, start(plan, ground, dirty))
