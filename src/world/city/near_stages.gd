class_name NearStages
extends RefCounted
## Near stages of the building stacks ([BuildingBatch]) only around the camera: full models, doors,
## occluders and snow caps. Far away a stack has just its far stage and its shadow copy. The
## choice is made in Rust (`near_field.rs`), the building here within a time budget per frame.
## Until the near stage stands, the far one stays visible, so there is never a hole.

const NATIVE := &"NearFieldNative"
## Mark of a far stage whose near stage is missing ([LodSwitch] shows it at any distance).
const META_ALONE := &"ohne_nah"
## Look around again once the camera has moved this far (m).
const STEP := 8.0
## Work time (µs) per frame: normally, and while something close is still coarse.
const BUDGET := 1500
## Models loaded ahead at a time.
const LOADS := 8
const BUDGET_URGENT := 6000
## After a jump of this many m the surroundings are built with that much time per frame.
const JUMP := 150.0
const BUDGET_JUMP := 30000

## The near stage of stack [param batch] ("group/model@zx,zz") has just been built.
signal built(batch: String)

var _city: Node3D
var _lod: LodSwitch
var _field: RefCounted
## Stack id -> [batch, Array[Transform3D]], and batch -> id.
var _stacks := {}
var _ids := {}
## Model key -> number of its near stages that stand.
var _users := {}
var _next := 0
var _build := PackedInt32Array()
var _drop := PackedInt32Array()
var _urgent := 0
var _last := Vector3.INF
var _looked := false
var _jumped := false


## null without the native library: then every stack gets its near stage at once.
static func create(city: Node3D, lod: LodSwitch) -> NearStages:
	if not ClassDB.class_exists(NATIVE):
		return null
	var out := NearStages.new()
	out._city = city
	out._lod = lod
	out._field = ClassDB.instantiate(NATIVE)
	return out


## Registers stack [param batch]; its near stage shows up to [param limit] m from [param center].
func put(batch: String, xfs: Array[Transform3D], center: Vector3, limit: float) -> void:
	forget(batch)
	_next += 1
	_ids[batch] = _next
	_stacks[_next] = [batch, xfs]
	_field.call(&"put", _next, center, limit)
	_looked = false
	_use(batch, 0)


## The stack is gone (build mode removed its nodes).
func forget(batch: String) -> void:
	if not _ids.has(batch):
		return
	var id: int = _ids[batch]
	if _city.has_node(BuildingBatch.label_of(batch)):
		_use(batch, -1)
	_ids.erase(batch)
	_stacks.erase(id)
	_field.call(&"erase", id)


## Called every frame with the camera position (not finite: nobody looks, all near stages go).
func update(eye: Vector3) -> void:
	_look(eye)
	_jumped = _jumped and _urgent > 0
	var busy := BUDGET_JUMP if _jumped else BUDGET_URGENT
	work(busy if _urgent > 0 else BUDGET)


## Near stages still missing around the last camera position.
func pending() -> int:
	return _build.size()


## Stacks so close that they should show their near stage but do not have it yet.
func coarse() -> int:
	return maxi(_urgent, 0)


## Builds and drops for up to [param usec] µs, at least one stack; what is not loaded yet waits.
func work(usec: int) -> void:
	var until := Time.get_ticks_usec() + usec
	while not (_build.is_empty() and _drop.is_empty()):
		var next := _loaded()
		if next >= 0:
			var id := _build[next]
			_build.remove_at(next)
			_urgent -= 1
			_make(id)
		elif _drop.is_empty():
			return
		else:
			_remove(_drop[-1])
			_drop.remove_at(_drop.size() - 1)
		if Time.get_ticks_usec() >= until:
			return


## Builds what is missing within [param reach] m of [param at] right now (someone enters a house
## there and its shell has to be found).
func require(at: Vector3, reach: float) -> void:
	for id: int in _field.call(&"missing", Vector2(at.x, at.z), reach):
		_make(id)


func _look(eye: Vector3) -> void:
	var gone := not eye.is_finite()
	if _looked and (not _last.is_finite() if gone else eye.distance_to(_last) < STEP):
		return
	_looked = true
	_jumped = _jumped or (not gone and not eye.distance_to(_last) < JUMP)
	_last = eye
	_field.call(&"look", eye)
	_build = _field.call(&"to_build")
	_drop = _field.call(&"to_drop")
	_urgent = _field.call(&"urgent")


## Place in [member _build] of the most urgent stack whose model is in memory, -1 without one.
func _loaded() -> int:
	for i: int in mini(LOADS, _build.size()):
		var stack: Array = _stacks.get(_build[i], [])
		if stack.is_empty() or BuildingNear.is_ready(_key(stack[0])):
			return i
	return -1


static func _key(batch: String) -> String:
	return batch.get_slice("@", 0)


## [param change] more near stages of the model of [param batch] stand; the last one gone, its
## meshes go too.
func _use(batch: String, change: int) -> void:
	var key := _key(batch)
	_users[key] = int(_users.get(key, 0)) + change
	if _users[key] <= 0:
		BuildingNear.let_go(key)


func _make(id: int) -> void:
	var stack: Array = _stacks.get(id, [])
	if stack.is_empty() or _city.has_node(BuildingBatch.label_of(stack[0])):
		return
	BuildingBatch.add_near(_city, _lod, stack[0], stack[1])
	_field.call(&"set_built", id, true)
	_use(stack[0], 1)
	built.emit(stack[0])


func _remove(id: int) -> void:
	var stack: Array = _stacks.get(id, [])
	if stack.is_empty() or not _city.has_node(BuildingBatch.label_of(stack[0])):
		return
	BuildingBatch.drop_near(_city, stack[0])
	_use(stack[0], -1)
	_field.call(&"set_built", id, false)
