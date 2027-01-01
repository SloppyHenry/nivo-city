class_name LifeFollow
extends RefCounted
## The city's life follows the map editor: once building pauses, traffic lights, lanes, cars,
## sidewalks and the places people visit are renewed in small steps ([LifeRebuild]). Switching
## to play finishes what is left ([method finish]).

## Idle time after the last change before the renewal starts, in ms.
const IDLE_MS := 2000
## Time per frame for the steps in ms.
const STEP_MS := 6.0

## Duration of the last renewal from its start to its end in ms.
var last_ms := 0.0

## Street trees; null = they stay as they are.
var trees: StreetTreeFollow = null

var _map: MapData
var _life: CityLife
var _editor: RoadEditor
var _work: LifeRebuild = null
## What [member _work] is for: revision of the streets (-1: only houses).
var _for := -1
var _edits := 0
var _t0 := 0
## Houses changed and the places are not yet sent anew (null = up to date).
var _cells: HouseCells = null
var _cells_ms := 0
## Start of the last renewal of the places.
var _places_ms := 0
var _graph: StreetGraph
var _graph_task := -1
var _graph_edits := -1
## Number of street changes (excluding terrain) that [member _graph] was built for.
var _graph_roads := -1
## Revision and time of the last change.
var _seen_stamp := -1
var _seen_ms := 0


func setup(map: MapData, life: CityLife, editor: RoadEditor) -> void:
	_map = map
	_life = life
	_editor = editor


## Every frame: keeps the street graph up to date and goes on with the renewal.
func process(streets_ready: bool) -> void:
	if _graph == null and _graph_task < 0 and streets_ready:
		prepare_graph()  # prepare early: later terrain changes only update heights
	if _graph_task >= 0 and _graph_edits != _editor.life_stamp() and not _editor.is_busy():
		prepare_graph()
	var stamp := _editor.life_stamp()
	if stamp != _seen_stamp:
		_seen_stamp = stamp
		_seen_ms = Time.get_ticks_msec()
	if _work != null:
		_go_on(stamp)
	elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_start_when_idle(stamp)


## true when no graph is computing in the background anymore.
func is_settled() -> bool:
	return _graph_task < 0 or WorkerThreadPool.is_task_completed(_graph_task)


## Whether the city still lives by an older map.
func is_busy() -> bool:
	return _work != null or _cells != null or _edits != _editor.life_stamp()


## Houses changed: the places people visit are sent anew once building pauses.
func places_changed(cells: HouseCells) -> void:
	_cells = cells
	_cells_ms = Time.get_ticks_msec()


## Moving parts of works (booms, rotors) come and go with their house at once.
func houses_shown(placed: Array[GlbPlacement]) -> void:
	WorksGates.attach(_life, placed)
	WorksMachines.attach(_life, placed)


## Prepares the street graph in the background (started after every finished change).
func prepare_graph() -> void:
	if _graph_task >= 0:
		if not WorkerThreadPool.is_task_completed(_graph_task):
			return
		_join_graph()
	_graph_edits = _editor.life_stamp()
	var plan := _editor.plan
	# Only the terrain changed: the shape stays, heights are updated (fast).
	var base := _graph if _graph != null and _graph_roads == _editor.edits else null
	_graph_roads = _editor.edits
	_graph_task = WorkerThreadPool.add_task(
		func() -> void:
			_graph = GraphHeights.patched(base, plan) if base != null else StreetGraph.build(plan)
	)


## Renews what goes by the streets right now if it is out of date (before playing).
func finish() -> void:
	_editor.process(true)
	var stamp := _editor.life_stamp()
	if _work != null and _for >= 0 and _for != stamp:
		_drop()
	if _work != null:
		_work.steps.finish()
		_done()
	if stamp == _edits:
		return
	if _graph_task < 0 or _graph_edits != stamp:
		prepare_graph()
	_join_graph()
	if _graph_edits != stamp:
		_graph = StreetGraph.build(_editor.plan)
		_graph_edits = stamp
		_graph_roads = _editor.edits
	_start_traffic(stamp)
	_work.steps.finish()
	_done()


## Waits for all background tasks (exactly once per task).
func shutdown() -> void:
	if _work != null:
		_drop()
	_join_graph()


func _join_graph() -> void:
	if _graph_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_graph_task)
	_graph_task = -1


func _start_when_idle(stamp: int) -> void:
	if _editor.is_busy() or Time.get_ticks_msec() - maxi(_seen_ms, _cells_ms) < IDLE_MS:
		return
	# Streets first: two background jobs must not read the same new graph for the first time.
	if stamp != _edits:
		if _graph_task >= 0 and _graph_edits == stamp and is_settled():
			_join_graph()
			_start_traffic(stamp)
	elif _cells != null:
		_start_places()


func _start_traffic(stamp: int) -> void:
	_t0 = Time.get_ticks_usec()
	_for = stamp
	_work = LifeRebuild.new(_life)
	_work.traffic(_graph, _editor.plan, _editor.ground)
	if trees != null:
		trees.add_to(_work.steps, _graph, _editor.plan, _editor.follow.field)


func _start_places() -> void:
	_t0 = Time.get_ticks_usec()
	_for = -1
	_places_ms = Time.get_ticks_msec()
	var placed := _cells.all_placed()
	_work = LifeRebuild.new(_life)
	_work.places(placed)
	_work.steps.add(func() -> void: CityGroundView.renew(_life, _graph, _editor.plan, _map, placed))


## One frame of work; a newer change of the streets starts it over.
func _go_on(stamp: int) -> void:
	if _for >= 0 and _for != stamp:
		_drop()
	elif _work.steps.run(STEP_MS):
		_done()


func _done() -> void:
	if _for >= 0:
		CityGroundView.renew(_life, _graph, _editor.plan, _map)
		_edits = _for
		if trees != null:  # people sit on the new benches, the new trees are solid
			places_changed(trees.cells)
	elif _cells_ms < _places_ms:  # no house changed since the work began
		_cells = null
	_work = null
	last_ms = float(Time.get_ticks_usec() - _t0) / 1000.0


func _drop() -> void:
	_work.steps.drop()
	_work = null
