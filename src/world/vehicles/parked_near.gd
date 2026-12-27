class_name ParkedNear
extends RefCounted
## Near meshes of the parked cars ([ParkedCars]) only around the camera: all of a city took over
## 800 MB. The cars of a cell are merged on a worker thread; until the mesh stands, the far one
## stays visible from close up as well.

const NATIVE := &"NearFieldNative"
## Merged this far (m) before the near mesh shows, dropped this much farther out.
const AHEAD := 70.0
const KEEP := 50.0
const STEP := 8.0
## Finished meshes added per frame.
const PER_FRAME := 1

var _cars: ParkedCars
var _field: RefCounted = null
## Cell id -> [far mesh, node name, car parts, snow parts, near mesh or null].
var _cells := {}
## Cell ids being merged -> worker task; finished ones wait as [id, mesh arrays].
var _tasks := {}
var _done: Array[Array] = []
var _next := 0
var _last := Vector3.INF
var _looked := false


func _init(cars: ParkedCars) -> void:
	_cars = cars
	if ClassDB.class_exists(NATIVE):
		_field = ClassDB.instantiate(NATIVE)
		_field.call(&"set_reach", AHEAD, KEEP)


## Registers a cell with its far mesh; without the native library its near mesh comes at once.
func put(far: MeshInstance3D, label: String, parts: Array, snow: Array) -> void:
	_next += 1
	_cells[_next] = [far, label, parts, snow, null]
	if _field == null:
		_show(_next, ParkedCarBake.merge_arrays(parts))
		return
	_field.call(&"put", _next, far.mesh.get_aabb().get_center(), ParkedCars.NEAR_END)
	_looked = false


## Forgets all cells (their nodes go with the parent's children).
func clear() -> void:
	for id: int in _cells:
		if _field != null:
			_field.call(&"erase", id)
	_cells.clear()
	_done.clear()


## Called every frame with the camera position.
func update(eye: Vector3) -> void:
	if _field == null:
		return
	for _i: int in mini(PER_FRAME, _done.size()):
		var next: Array = _done.pop_front()
		_show(next[0], next[1])
	if not eye.is_finite() or (_looked and eye.distance_to(_last) < STEP):
		return
	_looked = true
	_last = eye
	_field.call(&"look", eye)
	for id: int in _field.call(&"to_build"):
		_merge(id)
	for id: int in _field.call(&"to_drop"):
		_drop(id)


func _merge(id: int) -> void:
	_field.call(&"set_built", id, true)
	if _tasks.has(id):
		return
	var parts: Array = _cells[id][2]
	_tasks[id] = WorkerThreadPool.add_task(
		func() -> void:
			var arrays := ParkedCarBake.merge_arrays(parts)
			_merged.call_deferred(id, arrays)
	)


func _merged(id: int, arrays: Array) -> void:
	WorkerThreadPool.wait_for_task_completion(int(_tasks[id]))
	_tasks.erase(id)
	_done.append([id, arrays])


func _show(id: int, arrays: Array) -> void:
	var cell: Array = _cells.get(id, [])
	if cell.is_empty() or cell[4] != null or not is_instance_valid(cell[0]):
		return
	var near := _cars.add_mesh(ParkedCarBake.to_mesh(arrays), cell[1], 0.0, ParkedCars.NEAR_END)
	if near == null:
		return
	cell[4] = near
	(cell[0] as MeshInstance3D).visibility_range_begin = ParkedCars.NEAR_END
	# Parked cars carry the full snow cushion on roof, bonnet and boot.
	SnowCarCap.attach_merged(near, cell[3], ParkedCars.NEAR_END)


func _drop(id: int) -> void:
	_field.call(&"set_built", id, false)
	var cell: Array = _cells[id]
	if cell[4] == null:
		return
	(cell[0] as MeshInstance3D).visibility_range_begin = 0.0
	_cars.remove_child(cell[4])
	(cell[4] as Node).queue_free()
	cell[4] = null
