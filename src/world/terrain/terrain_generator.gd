class_name TerrainGenerator
extends RefCounted
## Landscape generator: template and sliders ([LandscapeParams]) give a relief with a flat
## town core, erosion carves ridges, gullies and debris fans, the water gathers into rivers
## and lakes (objects of [WaterSet]). The work runs in Rust (`LandscapeNative`, the relief on
## all cores) as one background task in stages (shape, erosion passes, water) with progress;
## [method finish] applies the result. Without the library a plain noise relief is made.

const NATIVE := &"LandscapeNative"

var params: Dictionary = {}
## Duration of the last run in ms (start to finish).
var last_ms := 0.0

var _field: HeightField
var _keep := PackedByteArray()
var _center := Vector2.ZERO
var _task := -1
var _done := 0
var _steps := 1
var _mutex := Mutex.new()
var _heights := PackedFloat32Array()
var _water: Dictionary = {}
var _t0 := 0


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## Starts the run for [param target]: [param keep] marks streets and houses
## ([LandscapeKeep]), [param center] is the middle of the town core (map middle if INF).
func start(
	target: HeightField,
	settings: Dictionary = {},
	keep: PackedByteArray = PackedByteArray(),
	center: Vector2 = Vector2.INF
) -> void:
	assert(_task < 0, "Generator läuft schon")
	_field = target
	params = LandscapeParams.complete(settings)
	_keep = keep
	_center = target.area().get_center() if center == Vector2.INF else center
	_done = 0
	_steps = 2 + (int(ClassDB.class_call_static(NATIVE, &"passes")) if available() else 0)
	_t0 = Time.get_ticks_usec()
	_task = WorkerThreadPool.add_task(_run, true, "Landschafts-Generator")


func is_running() -> bool:
	return _task >= 0


func is_done() -> bool:
	return _task >= 0 and WorkerThreadPool.is_task_completed(_task)


## Share 0..1 of the finished stages.
func progress() -> float:
	_mutex.lock()
	var n := _done
	_mutex.unlock()
	return float(n) / float(maxi(_steps, 1))


## Waits (if needed), writes heights, water cells, ground and water bodies into the grid.
func finish() -> HeightField:
	if _task < 0:
		return null
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var f := _field
	f.heights = _heights
	if _water.has("wasser"):
		f.water = _water["wasser"]
		f.soil = _water["boden"]
	else:
		f.water.fill(0)
		f.soil.fill(0)
	f.waters.clear()
	for r: PackedFloat32Array in _water.get("fluesse", []):
		f.waters.add_river(r)
	for l: Dictionary in _water.get("seen", []):
		f.waters.add_lake(f, l["punkt"], float(l["pegel"]), l["zellen"])
	f.mark_range(Rect2i(0, 0, f.cols, f.rows))
	last_ms = float(Time.get_ticks_usec() - _t0) / 1000.0
	return f


## Quitting: waits for the running task, drops the result.
func abandon() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _run() -> void:
	var f := _field
	if not available():
		_heights = _fallback(f)
		_step(_steps)
		return
	var p := LandscapeParams.pack(params, _center)
	var grid := Vector2i(f.cols, f.rows)
	var lim := Vector2(HeightField.MIN_HEIGHT, HeightField.MAX_HEIGHT)
	var base: PackedFloat32Array = ClassDB.class_call_static(
		NATIVE, &"shape", p, grid, f.origin, f.cell, lim, _keep, f.heights
	)
	_step(1)
	var h := base
	for k: int in _steps - 2:
		h = ClassDB.class_call_static(
			NATIVE, &"erode", h, base, p, grid, f.origin, f.cell, lim, _keep, k
		)
		_step(1)
	_water = ClassDB.class_call_static(NATIVE, &"water", h, p, grid, f.origin, f.cell, lim, _keep)
	_heights = h
	_step(1)


func _step(n: int) -> void:
	_mutex.lock()
	_done += n
	_mutex.unlock()


## Hills from plain noise (no erosion, no water) when the library is missing.
func _fallback(f: HeightField) -> PackedFloat32Array:
	var n := FastNoiseLite.new()
	n.seed = int(params["seed"])
	n.frequency = 1.0 / 600.0
	n.fractal_octaves = 4
	var h := PackedFloat32Array()
	h.resize(f.cols * f.rows)
	var amp := 14.0 * float(params["huegel"]) + 60.0 * float(params["relief"])
	for i: int in h.size():
		var p := f.center_of(i % f.cols, i / f.cols)
		h[i] = maxf(n.get_noise_2d(p.x, p.y) * amp, 0.0)
	return h
