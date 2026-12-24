class_name BuildB6Wiring
extends RefCounted
## Wiring in [BuildMode]: check panel, budget bar, start tool
## and gamepad. The panel reports the game start through [member ReadyPanel.play_pressed].

var panel: ReadyPanel
var budget: BudgetBar
var start_tool: PlayerStartTool
var stop_tool: StopTool
## Zones, special places and further starts ([BuildAreas]).
var areas := BuildAreas.new()
var pad: BuildPad
var pad_cursor: PadCursor
var toast: MapCheckToast
## Returns the editor's live [HeightField] (set once the terrain exists).
var field: Callable

var _map: MapData
var _maps: MapBuildBridge
var _play: Callable
var _generated_count: int
var _toggle_mode: Callable
var _cancel_tool: Callable
var _dock: BuildDock


func setup(ctx: BuildB6Context) -> void:
	_map = ctx.map
	_maps = ctx.maps
	_play = ctx.play
	_generated_count = ctx.generated_count
	_toggle_mode = ctx.toggle_mode
	_cancel_tool = ctx.cancel_tool
	_dock = ctx.dock
	panel = ReadyPanel.new()
	panel.name = "ReadyPanel"
	panel.session = ctx.maps.session
	panel.cam = ctx.cam
	panel.generated_count = ctx.generated_count
	panel.play_pressed.connect(_on_play)
	panel.marker = MapCheckMarker.new()
	ctx.scene.add_child(panel.marker)
	ctx.layer.add_child(panel)
	panel.job.extra_bytes = _extra_bytes
	panel.ground = _ground
	ctx.history.changed.connect(panel.job.invalidate)
	toast = MapCheckToast.new()
	ctx.layer.add_sibling(toast)
	budget = BudgetBar.new()
	ctx.dock.add_extra(budget)
	if not ctx.history.changed.is_connected(budget.invalidate):
		ctx.history.changed.connect(budget.invalidate)
	start_tool = PlayerStartTool.new()
	start_tool.setup(ctx.map, ctx.scene, ctx.cam, ctx.sv, ctx.history)
	start_tool.message.connect(ctx.dock.set_status)
	stop_tool = StopTool.new()
	stop_tool.setup(ctx.map, ctx.scene, ctx.cam, ctx.sv, ctx.history)
	stop_tool.message.connect(ctx.dock.set_status)
	areas.setup(ctx, _ground)
	areas.places.berth_at = _berth
	areas.starts_changed.connect(func() -> void: start_tool.restore(MapState.capture(_map)))
	ctx.history.changed.connect(areas.refresh)
	budget.refresh(_map, _generated_count)
	_setup_pad(ctx)


func _setup_pad(ctx: BuildB6Context) -> void:
	pad_cursor = PadCursor.new()
	pad_cursor.name = "PadCursor"
	ctx.layer.add_child(pad_cursor)
	pad = BuildPad.new()
	pad.setup(ctx.cam, ctx.dock, pad_cursor)
	pad.active = true
	pad.undo = ctx.undo
	pad.redo = ctx.redo
	pad.check = request_check
	pad.plan = ctx.plan
	pad.menu = _maps.open
	pad.toggle_mode = _toggle_mode
	pad.cancel = cancel_tool
	pad.focus_root = _focus_root


## Takes over the number of generator houses after loading.
func set_generated_count(count: int) -> void:
	_generated_count = count
	if panel != null:
		panel.generated_count = count
	if budget != null:
		budget.refresh(_map, count)


## Dock "▶ Play" / B: plays at once; errors only get a short notice (never blocking).
func request_play() -> bool:
	if _maps.blocking():
		return false
	var msg := MapCheck.summary(check_now())
	_on_play()
	if not msg.is_empty():
		toast.show_text("Spiel startet trotzdem. " + msg)
	return true


## Checks the map at once (save and play notices; the window checks in the background).
func check_now() -> Array[Dictionary]:
	var f: HeightField = field.call() if field.is_valid() else null
	return MapCheck.run(_map, _generated_count, f, _extra_bytes())


## Hands over the live terrain (from [BuildWiring], after the terrain exists).
func set_terrain(f: Callable) -> void:
	field = f
	if panel != null:
		panel.job.field = f


## After saving (the session became clean): the number of errors in the status line.
func _on_session_changed() -> void:
	if _maps.session.dirty:
		return
	var msg := MapCheck.summary(check_now())
	if not msg.is_empty():
		_dock.set_status("Gespeichert. " + msg)


## Size of the image files that would go into the map bundle next to `karte.json`.
func _extra_bytes() -> int:
	var id := _maps.session.map_id
	if id.is_empty():
		return 0
	var n := 0
	for file: String in MapData.EXTRA_FILES:
		var f := FileAccess.open(MapLibrary.user_dir(id).path_join(file), FileAccess.READ)
		if f != null:
			n += f.get_length()
	return n


func _ground(p: Vector2) -> float:
	var f: HeightField = field.call() if field.is_valid() else null
	return 0.0 if f == null else f.height_at(p.x, p.y)


## Boat berth in the water next to [param p]; Vector3.INF without one.
func _berth(p: Vector2) -> Vector3:
	WaterQuery.use_field(field.call() as HeightField if field.is_valid() else null)
	var probe := BoatPhysics.new()
	probe.use_world(null)
	return probe.berth(p)


## Dock "Check" / P: panel without starting the game.
func request_check() -> void:
	if not _maps.blocking():
		open_panel()


func open_panel() -> void:
	if panel == null:
		return
	if _maps.blocking():
		_maps.close()
	panel.session = _maps.session
	panel.open()


func close_panel() -> void:
	if panel != null and panel.visible:
		panel.close()


func set_tool(id: StringName) -> void:
	if start_tool != null:
		start_tool.set_active(id == &"start")
		stop_tool.set_active(id == &"stop")
	areas.set_tool(id)


func set_build_visible(on: bool) -> void:
	if start_tool != null:
		start_tool.set_build_visible(on)
		stop_tool.set_build_visible(on)
	areas.set_build_visible(on)


func tick(delta: float, mode: BuildSwitch.Mode) -> void:
	if budget != null:
		budget.tick(delta, _map, _generated_count)
	if panel != null:
		panel.tick(delta)
	var s := _maps.session
	if s != null and not s.changed.is_connected(_on_session_changed):
		s.changed.connect(_on_session_changed)
	if mode != BuildSwitch.Mode.BAUEN or pad == null:
		return
	pad.tick(delta)


## Joypad events; only active while building.
func handle_pad(event: InputEvent, mode: BuildSwitch.Mode) -> bool:
	if mode != BuildSwitch.Mode.BAUEN or pad == null or not pad.active:
		return false
	return pad.handle(event, mode)


func restore(state: Dictionary) -> void:
	if start_tool != null:
		start_tool.restore(state)
		stop_tool.restore(state)
	areas.restore(state)


## B/pad B: closes open dialogs first, then cancels the running tool.
func cancel_tool() -> void:
	if _maps.blocking():
		_maps.close()
		return
	if panel != null and panel.visible:
		close_panel()
		return
	_run(_cancel_tool)


func _focus_root() -> Control:
	if _maps.blocking():
		return _maps.focus_control()
	if panel != null and panel.visible:
		return panel
	if _dock != null and _dock.pad_focus != null and _dock.pad_focus.visible:
		return _dock.pad_focus
	return null


func _run(cb: Callable) -> void:
	if cb.is_valid():
		cb.call()


## Esc closes the panel; true if the key was consumed.
func handle_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if (
		key != null
		and key.pressed
		and not key.echo
		and key.physical_keycode == KEY_ESCAPE
		and panel != null
		and panel.visible
	):
		close_panel()
		return true
	return false


## Passes mouse movement (ghost) and clicks to the start and the stops tool.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		start_tool.motion(event)
		stop_tool.motion(event)
	return areas.handle_input(event) or start_tool.input(event) or stop_tool.input(event)


func _on_play() -> void:
	close_panel()
	_play.call()
