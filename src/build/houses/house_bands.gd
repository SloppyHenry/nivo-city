class_name HouseBands
extends RefCounted
## Street bands ([BuildingSnap.Band]) of the current network. The computation (graph of the whole
## plan, about 2.7 s) runs in the background and restarts after every street change; while
## it runs, the old bands apply ([method get_bands] without [param wait]).

var _bands: Array[BuildingSnap.Band] = []
var _result: Array[BuildingSnap.Band] = []
var _task := -1
var _job_edits := -2
var _have_edits := -2
var _want_edits := -2
var _want_plan: StreetPlanData


## Records the wanted revision ([param edits] counts the street changes) and starts if needed.
func request(plan: StreetPlanData, edits: int) -> void:
	_want_plan = plan
	_want_edits = edits
	poll()


## Collects a finished result and starts the next run.
func poll() -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_collect()
	if _task < 0 and _want_edits != _have_edits and _want_edits != _job_edits:
		_job_edits = _want_edits
		var plan := _want_plan
		_task = WorkerThreadPool.add_task(
			func() -> void: _result = BuildingSnap.bands_of(StreetGraph.build(plan))
		)


## Current bands; with [param wait] only once they belong to the wanted revision.
func get_bands(wait: bool = false) -> Array[BuildingSnap.Band]:
	while wait and _have_edits != _want_edits and (_task >= 0 or _job_edits != _want_edits):
		if _task < 0:
			poll()
		else:
			_collect_waiting()
	return _bands


func is_fresh() -> bool:
	return _have_edits == _want_edits


## Bands whose surroundings touch the rectangle around [param center] with half edge [param r].
func near(center: Vector2, r: float, wait: bool = false) -> Array[BuildingSnap.Band]:
	var box := Rect2(center - Vector2(r, r), Vector2(r, r) * 2.0)
	var out: Array[BuildingSnap.Band] = []
	for b: BuildingSnap.Band in get_bands(wait):
		var lo := Vector2(minf(b.a.x, b.b.x), minf(b.a.y, b.b.y))
		var hi := Vector2(maxf(b.a.x, b.b.x), maxf(b.a.y, b.b.y))
		if Rect2(lo, hi - lo).grow(b.half).intersects(box):
			out.append(b)
	return out


## Waits for a running run (before quitting or freeing).
func shutdown() -> void:
	if _task >= 0:
		_collect()


func _collect_waiting() -> void:
	_collect()
	poll()


func _collect() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_bands = _result
	_have_edits = _job_edits
