class_name MapCheckJob
extends RefCounted
## Map check in the background: after a change ([method invalidate]) and a short pause
## the map is read on the main thread ([method MapCheck.prepare], about a millisecond) and
## checked on a worker thread ([method MapCheck.finish]); [signal done] comes on the main
## thread. Without the native library the (fast) fallback runs at once.

signal done(list: Array[Dictionary])

## Pause after the last change before checking again (s).
const DELAY := 0.4

var map: MapData
## Returns the live [HeightField] of the editor (or null).
var field: Callable
## Returns the size of the image files that go into the bundle (bytes).
var extra_bytes: Callable
var generated_count := -1
## Last result and its times: wall time from start to result, and the main-thread part.
var result: Array[Dictionary] = []
var last_ms := 0.0
var prepare_ms := 0.0
var stale := true

var _task := -1
var _wait := 0.0
var _job: Dictionary = {}
var _out: Array[Dictionary] = []
var _t0 := 0


## Something changed: check again after [constant DELAY] s.
func invalidate() -> void:
	stale = true
	_wait = DELAY


func busy() -> bool:
	return _task >= 0


## Call every frame; [param wanted]: somebody shows the result (the list is open).
func tick(delta: float, wanted: bool) -> void:
	_poll()
	if not stale or not wanted or busy():
		return
	_wait -= delta
	if _wait <= 0.0:
		start()


## Starts a check now (a running one finishes first and is then repeated).
func start() -> void:
	if busy():
		stale = true
		return
	stale = false
	_t0 = Time.get_ticks_usec()
	var f: HeightField = field.call() if field.is_valid() else null
	var extra: int = extra_bytes.call() if extra_bytes.is_valid() else 0
	_job = MapCheck.prepare(map, generated_count, f, extra)
	prepare_ms = float(Time.get_ticks_usec() - _t0) / 1000.0
	if MapCheck.native():
		_task = WorkerThreadPool.add_task(_run)
		return
	_run()
	_finish()


## Waits for a running check (quit, tests).
func wait() -> void:
	if not busy():
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_finish()


func _run() -> void:
	_out = MapCheck.finish(_job)


func _poll() -> void:
	if busy() and WorkerThreadPool.is_task_completed(_task):
		wait()


func _finish() -> void:
	result = _out
	last_ms = float(Time.get_ticks_usec() - _t0) / 1000.0
	_job = {}
	done.emit(result)
