class_name SnowCapQueue
extends RefCounted
## Builds the caps of [SnowCaps] in the background, once per mesh and mode, and only once snow
## is on its way.

## Snowfall or cover (0..1) from which the caps are built ([WeatherView]); they show later, from
## [constant SnowCapSwitch.SHOW_AT] on.
const FIRST_FLAKES := 0.002
## Meshes read back per frame while playing, and the work time (ms) behind the loading screen.
const PER_FRAME := 1
const LOADING_MS := 25
## Time (µs) per frame for hanging up finished caps ([method show_soon]).
const SHOW_USEC := 2000
## Worker tasks at a time: each holds a copy of its mesh.
const MOST_TASKS := 8
## Modes of [SnowCaps] share four ids per mesh.
const MODES := 4

static var _cache: Dictionary = {}
## true: a weather view calls [method pump], and without snow no caps are built at all (on a big
## map they take a gigabyte and many seconds). Without one (tools, tests) they start at once.
static var on_demand := false
static var wanted := true
## Requests waiting for [method pump]: [mesh, id, mode].
static var _later: Array[Array] = []
## Main-thread time spent on caps since start (µs), for the load report.
static var build_usec := 0
static var _waiting: Dictionary = {}
## Running worker tasks by the ids of [member _waiting].
static var _tasks: Dictionary = {}
## Mesh arrays of the car caps by the id of their mesh: reading a mesh back makes the main
## thread wait for the graphics card, once per parked car.
static var _car_arrays: Dictionary = {}
## Finished caps that wait for their frame.
static var _shows: Array[Callable] = []


## True while worker threads are still building snow cap meshes.
static func is_busy() -> bool:
	return not _tasks.is_empty() or (wanted and not _later.is_empty())


## Starts waiting builds once snow is on its way; called every frame.
static func pump() -> void:
	var until := Time.get_ticks_usec() + SHOW_USEC
	while not _shows.is_empty():
		(_shows.pop_front() as Callable).call()
		if Time.get_ticks_usec() >= until:
			break
	if not wanted:
		return
	var loading := WorldLoadScreen.is_active()
	var t0 := Time.get_ticks_msec()
	var n := 0
	while not _later.is_empty() and _tasks.size() < MOST_TASKS:
		var next: Array = _later.pop_front()
		_start(next[0], next[1], next[2])
		n += 1
		if Time.get_ticks_msec() - t0 >= LOADING_MS if loading else n >= PER_FRAME:
			break


## Drops the caps of [param mesh], which is about to go ([BuildingNear]), and the requests for it:
## without snow they wait for good and would keep the mesh of every house ever passed in memory.
static func forget_mesh(mesh: Mesh) -> void:
	for mode: int in MODES:
		var id := mesh.get_instance_id() * MODES + mode
		_cache.erase(id)
		if not _tasks.has(id):
			_waiting.erase(id)
	_later = _later.filter(func(e: Array) -> bool: return e[0] != mesh)


## Calls [param show] in one of the next frames, a few per frame: dozens of groups of parked cars
## get their snow at the same moment.
static func show_soon(show: Callable) -> void:
	if on_demand:
		_shows.append(show)
	else:
		show.call()


## Drops all caps and waiting requests (the city they belong to is gone).
static func forget() -> void:
	_later.clear()
	_shows.clear()
	_cache.clear()
	_car_arrays.clear()
	for id: int in _waiting.keys():
		if not _tasks.has(id):
			_waiting.erase(id)


## Waits for the running tasks and drops everything. Before the engine shuts down: a task still
## building while it does takes the process with it.
static func finish_all() -> void:
	for id: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(int(_tasks[id]))
	_tasks.clear()
	forget()


## Calls [param done] with the cap mesh of [param mesh] (null if it has no
## snowy faces; callers check). The caps are built on a worker thread, so loading does not
## wait for them; they appear a moment later. Cached per mesh.
## Nothing is called once [param owner] is gone (loading replaces most stacks of houses).
## [param mode]: [constant SnowCaps.BUILDING], [constant SnowCaps.VEHICLE] ….
static func request(
	mesh: Mesh, done: Callable, mode := SnowCaps.BUILDING, owner: Node = null
) -> void:
	if mesh == null:
		return
	var id := mesh.get_instance_id() * 4 + mode
	var who := 0 if owner == null else owner.get_instance_id()
	if _cache.has(id):
		done.call(_cache[id])
		return
	if _waiting.has(id):
		(_waiting[id] as Array).append([done, who])
		return
	_waiting[id] = [[done, who]]
	if on_demand:
		_later.append([mesh, id, mode])
	else:
		_start(mesh, id, mode)


## Mesh arrays of the car cap [param caps].
static func car_arrays(caps: ArrayMesh) -> Array:
	var known: Array = _car_arrays.get(caps.get_instance_id(), [])
	return known if not known.is_empty() else caps.surface_get_arrays(0)


## Gets the caps on a worker thread: from their file ([SnowCapFiles]), else built from a copy of
## the mesh data.
static func _start(mesh: Mesh, id: int, mode: int) -> void:
	var file := SnowCapFiles.path_of(mesh)
	if FileAccess.file_exists(file):
		_tasks[id] = WorkerThreadPool.add_task(
			func() -> void:
				var stored: Variant = SnowCapFiles.read(file)
				(func() -> void: _loaded(mesh, id, mode, stored)).call_deferred()
		)
		return
	_build(mesh, id, mode)


static func _loaded(mesh: Mesh, id: int, mode: int, stored: Variant) -> void:
	if not _tasks.has(id):
		return  # dropped by finish_all
	if stored is Array:
		_finish(id, stored as Array, mode)
		return
	WorkerThreadPool.wait_for_task_completion(int(_tasks[id]))
	_build(mesh, id, mode)


static func _build(mesh: Mesh, id: int, mode: int) -> void:
	var t0 := Time.get_ticks_usec()
	var file := SnowCapFiles.path_of(mesh)
	var surfaces: Array = []
	for s: int in mesh.get_surface_count():
		surfaces.append(mesh.surface_get_arrays(s))
	build_usec += Time.get_ticks_usec() - t0
	_tasks[id] = WorkerThreadPool.add_task(
		func() -> void:
			var arrays := SnowCaps.build_arrays(surfaces, mode)
			SnowCapFiles.write(file, arrays)
			(func() -> void: _finish(id, arrays, mode)).call_deferred()
	)


static func _finish(id: int, arrays: Array, mode: int) -> void:
	# The pool keeps a task with everything it holds (here the copied mesh data, over 1 GB for a
	# city) until someone waits for it.
	if _tasks.has(id):
		WorkerThreadPool.wait_for_task_completion(int(_tasks[id]))
		_tasks.erase(id)
	var caps: ArrayMesh = null
	if not arrays.is_empty():
		caps = SnowCaps._to_mesh(arrays, SnowCapMaterials.for_mode(mode))
		if mode == SnowCaps.VEHICLE:
			_car_arrays[caps.get_instance_id()] = arrays
	var calls: Array = _waiting.get(id, [])
	_waiting.erase(id)
	# Everybody who asked is gone, the mesh maybe too: nobody could find or free the caps.
	if calls.any(func(e: Array) -> bool: return e[1] == 0 or is_instance_id_valid(e[1])):
		_cache[id] = caps
	for entry: Array in calls:
		var done: Callable = entry[0]
		var who: int = entry[1]
		if done.is_valid() and (who == 0 or is_instance_id_valid(who)):
			done.call(caps)
