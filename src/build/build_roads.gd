class_name BuildRoads
extends RefCounted
## Road building in build mode: connects [RoadTool], [RoadEditor], [RoadStore], preview, bar,
## far stage and 2D plan. [BuildMode] passes input in and map changes out.

signal save_done(ok: bool, path: String)
## The map has no folder name yet; the menu should open "Save as".
signal need_name

## Idle time after the last change before the lane network is prepared, in ms.
const LIFE_IDLE_MS := 2000

var tool := RoadTool.new()
var editor := RoadEditor.new()
var store := RoadStore.new()
var bar := RoadBar.new()
var active := false
## Duration of the last lane network rebuild in ms.
var lanes_ms := 0.0

var _map: MapData
var session: MapSession
var _scene: Node3D
var _life: CityLife
var _far: FarStreets
var plans: Array[BuildPlan] = []
var _life_edits := 0
## Houses changed and the places are not yet sent anew (null = up to date).
var _places_cells: HouseCells = null
var _places_ms := 0
var _graph: StreetGraph
var _graph_task := -1
var _graph_edits := -1
## Number of street changes (excluding terrain) that [member _graph] was built for.
var _graph_roads := -1
## Revision and time of the last change (for preparing the lane network while idle).
var _seen_stamp := -1
var _seen_ms := 0
var _label := RoadLabel.new()
## To be set before [method setup]: UI and 2D plans.
var layer: CanvasLayer


func setup(
	map: MapData, scene: Node3D, life: CityLife, history: BuildHistory, far: FarStreets
) -> void:
	_map = map
	_scene = scene
	_life = life
	_far = far
	store.name = "RoadStore"
	scene.add_child(store)
	store.adopt(scene.get_node("Streets") as StreetBuilder, not map.terrain.is_empty())
	var prov := RoadProvisional.new()
	scene.add_child(prov)
	var preview := RoadPreview.new()
	scene.add_child(preview)
	editor.setup(map, history, store, prov)
	editor.rebuilt.connect(_on_rebuilt)
	life.road.use_store(store, editor)
	var city := scene.get_node("Buildings") as CityBuildings
	tool.editor = editor
	tool.lift.editor = editor
	tool.preview = preview
	tool.label = _label
	tool.houses = city.placements
	tool.kit = city.kit
	tool.hider = BuildingHider.new()
	tool.hider.setup(city)
	layer.add_child(_label)
	bar.visible = false
	bar.mode_selected.connect(func(m: int) -> void: tool.set_mode(m as RoadTool.Mode))
	bar.class_selected.connect(tool.set_class)
	bar.spacing_changed.connect(func(v: float) -> void: tool.grid_spacing = v)
	bar.lift_step.connect(_lift_step)
	bar.finish_pressed.connect(func() -> void: act(&"finish", 0))
	bar.back_pressed.connect(func() -> void: act(&"back", 0))
	bar.kind_row.kind_selected.connect(_set_kind)


## Draw the street far stage on the terrain (null = flat).
func set_far_ground(g: GroundHeight) -> void:
	_far.ground = g


func set_active(on: bool) -> void:
	active = on
	bar.visible = on
	if not on:
		tool.cancel()
		bar.kind_row.auto_underground(false)


## true when street tiles are in place and no graph is computing in the background anymore.
func is_settled() -> bool:
	var graph_done := _graph_task < 0 or WorkerThreadPool.is_task_completed(_graph_task)
	return store.is_ready() and graph_done and not editor.is_busy()


## Every frame: finish the split, insert finished background jobs.
func process() -> void:
	store.poll()
	editor.process()
	if active:
		bar.kind_row.auto_underground(tool.goes_below())
		bar.show_drawing(tool.is_drawing())
	if _graph == null and _graph_task < 0 and store.is_ready():
		prepare_graph()  # prepare early: later terrain changes only update heights
	if _graph_task >= 0 and _graph_edits != editor.life_stamp() and not editor.is_busy():
		prepare_graph()
	_prepare_life_when_idle()


## Houses changed: the places people visit are sent anew once building pauses.
func places_changed(cells: HouseCells) -> void:
	_places_cells = cells
	_places_ms = Time.get_ticks_msec()


func _refresh_places_when_idle() -> void:
	if _places_cells == null or _life == null:
		return
	if Time.get_ticks_msec() - _places_ms < LIFE_IDLE_MS:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	_life.refresh_places(_places_cells.all_placed())
	CityGroundView.renew(_life, _graph, editor.plan, _map, _places_cells.all_placed())
	_places_cells = null


## Prepares the lane network while idle: 2 s after the last change, graph finished, no key
## pressed. Then switching to play takes hardly any time.
func _prepare_life_when_idle() -> void:
	_refresh_places_when_idle()
	var stamp := editor.life_stamp()
	if stamp != _seen_stamp:
		_seen_stamp = stamp
		_seen_ms = Time.get_ticks_msec()
	if (
		stamp == _life_edits
		or editor.is_busy()
		or _graph_task < 0
		or _graph_edits != stamp
		or not WorkerThreadPool.is_task_completed(_graph_task)
		or Time.get_ticks_msec() - _seen_ms < LIFE_IDLE_MS
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	):
		return
	rebuild_life()


## Pointer moved ([world] already on the ground).
func motion(world: Vector2, shift: bool, height: float, screen: Vector2) -> void:
	if active and store.is_ready():
		tool.motion(world, shift, height, screen)


## Tool input; true if handled.
func input(event: InputEvent) -> bool:
	if not active:
		return false
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return false
	return tool.press()


## Tool actions of [ToolKeys].
func act(name: StringName, arg: int) -> bool:
	match name:
		&"mode":
			return bar.pick(arg)
		&"finish", &"cancel":
			return tool.cancel()
		&"back":
			return tool.back()
		&"size":
			if tool.mode == RoadTool.Mode.GRID:
				bar.spacing.nudge(arg)
			elif RoadTool.HEIGHT_MODES.has(tool.mode):
				_lift_step(arg)
			return tool.mode == RoadTool.Mode.GRID or RoadTool.HEIGHT_MODES.has(tool.mode)
	return false


func restore(state: Dictionary) -> void:
	editor.restore(state)
	tool.sync_houses(_map)


func _on_rebuilt(tiles: Array, _lines: Array) -> void:
	if not editor.is_busy():
		prepare_graph()
	_far.rebuild_tiles(_map, tiles)
	for p: BuildPlan in plans:
		if p != null:  # not created yet at startup (terrain under the map)
			p.refresh()


## Saves the open map through the session; without an ID, "Save as" follows.
func save() -> void:
	_store_profiles()
	if session != null:
		if session.save():
			bar.set_status("gespeichert")
			save_done.emit(true, MapLibrary.user_dir(session.map_id))
			return
		if session.map_id.is_empty():
			need_name.emit()
			bar.set_status("Bitte Namen wählen")
			return
	elif _map != null:
		var n := MapStore.user_dir(_safe_name(_map.map_name))
		var ok := MapStore.save_map(_map, n)
		bar.set_status("gespeichert" if ok else _save_error())
		save_done.emit(ok, n)
		return
	bar.set_status(_save_error())
	save_done.emit(false, "")


## Failure text with the first reason of the map check (shown to the user).
static func _save_error() -> String:
	if MapStore.last_errors.is_empty():
		return "Speichern fehlgeschlagen"
	return "Speichern fehlgeschlagen: %s" % str(MapStore.last_errors[0])


## Height of the next point one step up/down ([param direction] 0: only show).
func _lift_step(direction: int) -> void:
	tool.lift.step(direction)
	bar.show_lift(tool.lift.offset)
	tool.refresh()


## Construction kind of the next streets ([StreetKind]: 0 automatic, bridge, tunnel).
func _set_kind(kind: int) -> void:
	tool.lift.forced = kind
	tool.refresh()


## Street heights go into the map (`profil`) once they are more than flat.
func _store_profiles() -> void:
	var f := editor.follow
	if f != null and (f.active or TerrainFollow.has_fixed(editor.plan)):
		SegmentProfile.store(_map, editor.plan)


static func _safe_name(raw: String) -> String:
	var out := ""
	for ch: String in raw.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	return out.substr(0, 40) if not out.is_empty() else "karte"


## Shutdown: waits for all background tasks (exactly once per task).
func shutdown() -> void:
	if editor != null:
		editor.shutdown()
	if _graph_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_graph_task)
		_graph_task = -1


## Prepares the street graph in the background (started after every finished change).
func prepare_graph() -> void:
	if _graph_task >= 0:
		if not WorkerThreadPool.is_task_completed(_graph_task):
			return
		WorkerThreadPool.wait_for_task_completion(_graph_task)
	_graph_edits = editor.life_stamp()
	var plan := editor.plan
	# Only the terrain changed: the shape stays, heights are updated (fast).
	var base := _graph if _graph != null and _graph_roads == editor.edits else null
	_graph_roads = editor.edits
	_graph_task = WorkerThreadPool.add_task(
		func() -> void:
			_graph = GraphHeights.patched(base, plan) if base != null else StreetGraph.build(plan)
	)


## Rebuilds traffic lights, lane network, traffic and citizens if the network changed.
func rebuild_life() -> void:
	editor.process(true)
	if editor.life_stamp() == _life_edits:
		return
	var t0 := Time.get_ticks_usec()
	if _graph_task < 0 or _graph_edits != editor.life_stamp():
		prepare_graph()
	WorkerThreadPool.wait_for_task_completion(_graph_task)
	_graph_task = -1
	if _graph_edits != editor.life_stamp():
		_graph = StreetGraph.build(editor.plan)
		_graph_edits = editor.life_stamp()
		_graph_roads = editor.edits
	_life.rebuild_traffic(_graph, editor.plan)
	CityGroundView.renew(_life, _graph, editor.plan, _map)
	_life_edits = editor.life_stamp()
	lanes_ms = float(Time.get_ticks_usec() - t0) / 1000.0
