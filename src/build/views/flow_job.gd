class_name FlowJob
extends RefCounted
## Water flow of a large field in the background ([BuildViews] uses it once a pass takes
## longer than [constant BuildViews.FLOW_LIVE_MS]): works on copies, so the editor keeps
## painting; the newest request wins, older results are dropped.

## Duration of the last pass in ms (Rust only, without the upload).
var ms := 0.0
var _task := -1
var _data := PackedByteArray()
var _again: Array = []


func running() -> bool:
	return _task >= 0


## Starts a pass on copies of [param heights] and [param wet]; while one runs, the
## newest request waits and starts when it ends.
func start(heights: PackedFloat32Array, size: Vector2i, wet: PackedByteArray) -> void:
	if _task >= 0:
		_again = [heights.duplicate(), size, wet.duplicate()]
		return
	_data = PackedByteArray()
	_task = WorkerThreadPool.add_task(
		_run.bind(heights.duplicate(), size, wet.duplicate()), false, "Abfluss"
	)


func _run(heights: PackedFloat32Array, size: Vector2i, wet: PackedByteArray) -> void:
	var t0 := Time.get_ticks_usec()
	_data = ClassDB.class_call_static(
		ViewRasters.NATIVE, &"flow", heights, size, wet, ViewCatalog.SINK_MAX
	)
	ms = float(Time.get_ticks_usec() - t0) / 1000.0


## Result of a finished pass (once), else empty; starts a waiting request.
func poll() -> PackedByteArray:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return PackedByteArray()
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var out := _data
	if not _again.is_empty():
		var a := _again
		_again = []
		start(a[0], a[1], a[2])
		return PackedByteArray()  # stale: the newer pass follows
	return out


func shutdown() -> void:
	_again = []
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
