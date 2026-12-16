class_name InteriorLoader
extends Node
## Loads interiors in the background: GLB via a ResourceLoader thread, then
## model and floor data in the WorkerThreadPool. The main thread only checks the
## state and reports finished floors. Small LRU cache for models and floors.

signal floor_ready(model_key: String, floor_index: int)

const MAX_FLOORS := 4
const MAX_MODELS := 3
## Main thread time per frame for copying mesh data ([InteriorReader].step).
const READ_BUDGET_USEC := 3000

var catalog: InteriorCatalog = null
## Off: everything right away on the main thread (tests). The tasks read mesh data via
## the RenderingServer, which needs the main thread; blocking on
## them in the main thread would deadlock.
var use_threads := true

var _models: Dictionary = {}
var _model_order: Array[String] = []
var _floors: Dictionary = {}
var _floor_order: Array[String] = []
## Waiting floors per model until the GLB is loaded: key -> Array[Vector2i(floor, shell)].
var _waiting: Dictionary = {}
## Loaded GLBs whose mesh data is still being copied: key -> {scene, reader}.
var _reading: Dictionary = {}
## Laufende Aufgaben: job -> task_id; Ergebnisse unter [_mutex].
var _jobs: Dictionary = {}
var _done: Dictionary = {}
var _mutex := Mutex.new()


static func job_of(model_key: String, floor_index: int, with_shell: bool) -> String:
	return "%s#%d#%d" % [model_key, floor_index, int(with_shell)]


## Requests floor [floor_index] of [model_key]; calling it repeatedly is cheap.
func request(model_key: String, floor_index: int, with_shell := false) -> void:
	var job := job_of(model_key, floor_index, with_shell)
	if _floors.has(job) or _jobs.has(job) or catalog == null or not catalog.has(model_key):
		return
	if _models.has(model_key):
		_start(job, model_key, null, floor_index, with_shell)
		return
	if bool(catalog.entry(model_key).get("erzeugt", false)):
		_start(job, model_key, null, floor_index, with_shell)
		return
	var want := Vector2i(floor_index, int(with_shell))
	if _waiting.has(model_key):
		if not (_waiting[model_key] as Array).has(want):
			(_waiting[model_key] as Array).append(want)
		return
	if not use_threads:
		var scene := load(BuildingAssets.path(model_key)) as PackedScene
		_start(job, model_key, scene, floor_index, with_shell)
		return
	_waiting[model_key] = [want]
	ResourceLoader.load_threaded_request(BuildingAssets.path(model_key), "PackedScene")


## Finished floor data or {} (moves the entry to the front of the LRU).
func floor_data(model_key: String, floor_index: int, with_shell := false) -> Dictionary:
	var job := job_of(model_key, floor_index, with_shell)
	if not _floors.has(job):
		return {}
	_touch(_floor_order, job)
	return _floors[job]


func model(model_key: String) -> InteriorModel:
	return _models.get(model_key)


func is_busy() -> bool:
	return not _jobs.is_empty() or not _waiting.is_empty()


## Releases all floors of [model_key] (after leaving).
func release(model_key: String) -> void:
	for job: String in _floor_order.duplicate():
		if job.begins_with(model_key + "#"):
			_floors.erase(job)
			_floor_order.erase(job)


## Forgets the model too (benchmark runs: approach cold).
func drop_model(model_key: String) -> void:
	release(model_key)
	_models.erase(model_key)
	_model_order.erase(model_key)


func _process(_delta: float) -> void:
	_poll()


func _poll() -> void:
	_poll_scenes()
	_poll_reading()
	for job: String in _jobs.keys():
		if WorkerThreadPool.is_task_completed(_jobs[job]):
			WorkerThreadPool.wait_for_task_completion(_jobs[job])
			_jobs.erase(job)
			_finish(job)


## Loaded GLBs move on to copying their mesh data.
func _poll_scenes() -> void:
	for key: String in _waiting.keys():
		var path := BuildingAssets.path(key)
		if (
			_reading.has(key)
			or (
				ResourceLoader.load_threaded_get_status(path)
				== ResourceLoader.THREAD_LOAD_IN_PROGRESS
			)
		):
			continue
		var scene := ResourceLoader.load_threaded_get(path) as PackedScene
		_reading[key] = {"scene": scene, "reader": InteriorReader.new(scene, key)}


## One model at a time; its floors start once everything is copied.
func _poll_reading() -> void:
	if _reading.is_empty():
		return
	var key: String = _reading.keys()[0]
	var reader: InteriorReader = _reading[key]["reader"]
	if not reader.step(READ_BUDGET_USEC):
		return
	var scene: PackedScene = _reading[key]["scene"]
	for want: Vector2i in _waiting[key]:
		var job := job_of(key, want.x, want.y == 1)
		_start(job, key, scene, want.x, want.y == 1, reader.read)
	_waiting.erase(key)
	_reading.erase(key)


func _start(
	job: String, key: String, scene: PackedScene, floor_index: int, shell: bool, read := {}
) -> void:
	var m: InteriorModel = _models.get(key)
	var want := {"key": key, "entry": catalog.entry(key), "etage": floor_index, "huelle": shell}
	want["read"] = read
	if not use_threads:
		_build(job, scene, m, want)
		_finish(job)
		return
	var task := func() -> void: _build(job, scene, m, want)
	_jobs[job] = WorkerThreadPool.add_task(task, false, "Innenraum " + job)


## Runs in the thread: model (if new) and floor data.
## [want]: {key, entry, etage, huelle, read}.
func _build(job: String, scene: PackedScene, m: InteriorModel, want: Dictionary) -> void:
	if m == null and want["entry"].has("adresse"):
		m = InteriorFlatModel.from_entry(want["key"], want["entry"])
	elif m == null and bool(want["entry"].get("erzeugt", false)):
		m = InteriorGeneratedModel.from_entry(want["key"], want["entry"])
	elif m == null:
		m = InteriorModel.from_scene(want["key"], scene, want["entry"], want["read"])
	var data := m.floor_data(want["etage"], want["huelle"]) if m != null else {}
	_mutex.lock()
	_done[job] = {"model": m, "data": data}
	_mutex.unlock()


func _finish(job: String) -> void:
	_mutex.lock()
	var result: Dictionary = _done.get(job, {})
	_done.erase(job)
	_mutex.unlock()
	var m: InteriorModel = result.get("model")
	if m == null:
		push_warning("Innenraum %s nicht ladbar" % job)
		return
	if not _models.has(m.key):
		_models[m.key] = m
	_touch(_model_order, m.key)
	_floors[job] = result["data"]
	_touch(_floor_order, job)
	_trim()
	floor_ready.emit(m.key, int((result["data"] as Dictionary)["etage"]))


func _trim() -> void:
	while _floor_order.size() > MAX_FLOORS:
		_floors.erase(_floor_order.pop_front())
	while _model_order.size() > MAX_MODELS:
		drop_model(_model_order[0])  # floors without their model would be unusable


static func _touch(order: Array[String], item: String) -> void:
	order.erase(item)
	order.append(item)
