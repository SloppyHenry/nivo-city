class_name TerrainEncodeJob
extends RefCounted
## Encodes the height grid in the background ([TerrainCodec], ≈ 17 ms for the whole map) so
## the stroke end doesn't wait for it. Works on a copy of the grid.

var _task := -1
var _snap: HeightField
var _out: Dictionary = {}


## Starts encoding a copy of [param f]; a running job is finished first.
func start(f: HeightField) -> void:
	abandon()
	_snap = HeightField.create(f.area(), f.cell)
	_snap.copy_from(f)
	_out = {}
	_task = WorkerThreadPool.add_task(_run, false, "Gelaende-Kodieren")


func is_running() -> bool:
	return _task >= 0


func is_done() -> bool:
	return _task >= 0 and WorkerThreadPool.is_task_completed(_task)


## Waits if needed and returns the dictionary for `gelaende` (empty: flat terrain).
func finish() -> Dictionary:
	abandon()
	var out := _out
	_out = {}
	_snap = null
	return out


## Waits for a running job (the result stays available through [method finish]).
func abandon() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _run() -> void:
	_out = TerrainCodec.encode(_snap)
