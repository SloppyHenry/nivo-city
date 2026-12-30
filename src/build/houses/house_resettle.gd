class_name HouseResettle
extends RefCounted
## Shops and homes follow the map while building: once a change to streets, squares or water is
## done, the houses near it get the model that belongs there now ([HouseStand]). Undo and redo
## need nothing of their own, they change the same things back. The rule is read anew in the
## background and says where something differs; the houses there follow in small steps per frame.

## Quiet time after the last change in ms.
const REST_MS := 250
## Time per frame for asking the houses in µs.
const STEP_US := 2000

## Duration of the last pass from its start to the last house in ms.
var last_ms := 0.0
## Longest time a single frame of the last pass took in ms.
var worst_ms := 0.0
## Houses asked and changed in the last pass.
var asked := 0
var changed := 0

var _map: MapData
var _editor: RoadEditor
var _sync: HouseSync
var _history: BuildHistory
## State the houses stand by; null until the first pass, which only reads it: a loaded map
## already stands by its streets. If something was built before that, all houses are asked.
var _stand: HouseStand
var _next: HouseStand
var _task := -1
## Cells of the city still to be asked.
var _todo: Array[Vector2i] = []
var _running := false
var _open := true
var _since := 0
var _t0 := 0
var _plan: StreetPlanData
var _field: HeightField
var _terrain := {}


func setup(map: MapData, editor: RoadEditor, sync: HouseSync, history: BuildHistory) -> void:
	_map = map
	_history = history
	_editor = editor
	_sync = sync
	_sync.stand_of = current


## The rule for the map as it is now.
func current() -> HouseStand:
	_watch()
	if _editor.is_planning():  # the streets as they will be: waits for them
		return HouseStand.of(_editor.plan, _editor.follow.field)
	if _stand != null and _task < 0 and not _open:
		return _stand
	return HouseStand.of(_editor.plan, _editor.follow.field)


func is_busy() -> bool:
	_watch()
	return _open or _running


## Call every frame; [param hold]: something else is still changing houses.
func process(hold: bool) -> void:
	_watch()
	if _running:
		_step(STEP_US)
	elif _open and not hold and Time.get_ticks_msec() - _since >= REST_MS:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _loaded():
			_start()


## Whether the streets of a map just opened lie on its terrain (that cuts their lines anew).
func _loaded() -> bool:
	var on_terrain := _editor.terrain_edits > 0 or _map.terrain.is_empty()
	return _editor.store.is_ready() and on_terrain


## Everything right away (before playing).
func finish() -> void:
	if _editor.is_planning():
		_open = _editor.plan != _plan  # reading the plan waits for it
	_watch()
	while _running or _open:
		if not _running:
			_start()
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_read()
		_step(-1)


## Waits for the background part without using it.
func shutdown() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_running = false


## Notices a new street plan (every change of the network makes one) or terrain.
func _watch() -> void:
	if _editor.is_planning():
		_open = true
		_since = Time.get_ticks_msec()
		return
	var field := _editor.follow.field
	if _plan == _editor.plan and _field == field and is_same(_terrain, _map.terrain):
		return
	_plan = _editor.plan
	_field = field
	_terrain = _map.terrain
	_open = true
	_since = Time.get_ticks_msec()


func _start() -> void:
	_t0 = Time.get_ticks_usec()
	_open = false
	_running = true
	asked = 0
	changed = 0
	worst_ms = 0.0
	var plan := _plan
	var water := HouseStand.water_of(_field)
	var old := _stand
	_next = HouseStand.new()
	_task = WorkerThreadPool.add_task(_prepare.bind(_next, old, plan, water))
	_note(_t0)


## In the background: reads the map and finds the cells that may differ.
func _prepare(next: HouseStand, old: HouseStand, plan: StreetPlanData, water: Array) -> void:
	next.fill(plan, water)
	if old != null:
		_todo = next.changed_since(old)


func _read() -> void:
	_task = -1
	if _stand == null and _history.can_undo():
		_todo = _sync.cells.house_cells()
	_stand = _next


## Goes on for [param budget] µs (-1 = to the end): asks houses, then rebuilds one cell.
func _step(budget: int) -> void:
	var t := Time.get_ticks_usec()
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_read()
	while not _todo.is_empty() and (budget < 0 or Time.get_ticks_usec() - t < budget):
		_ask(_todo.pop_back())
	if _todo.is_empty():
		_show(budget < 0)
	_note(t)


func _ask(c: Vector2i) -> void:
	for p: GlbPlacement in _sync.cells.houses_of(c):
		var model := _stand.model_for(p)
		asked += 1
		if model != p.model:
			_sync.cells.set_model(p, model)
			changed += 1


func _show(at_once: bool) -> void:
	if changed > 0:
		if at_once:
			_sync.cells.flush()
		elif _sync.cells.flush_next():
			return
		_sync.changed.emit()
		_sync.applied.emit()
	_running = false
	last_ms = float(Time.get_ticks_usec() - _t0) / 1000.0


func _note(since: int) -> void:
	worst_ms = maxf(worst_ms, float(Time.get_ticks_usec() - since) / 1000.0)
