class_name BuildB6Wiring
extends RefCounted
## Wiring in [BuildMode]: check panel, budget bar, start tool
## and gamepad. The panel reports the game start through [member ReadyPanel.play_pressed].

var panel: ReadyPanel
var budget: BudgetBar
var start_tool: PlayerStartTool
var stop_tool: StopTool
var pad: BuildPad
var pad_cursor: PadCursor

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
	ctx.layer.add_child(panel)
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


## Dock "▶ Play" / B: play directly without issues, otherwise open the check panel.
func request_play() -> bool:
	if _maps.blocking():
		return false
	var issues := MapCheck.run(_map, _generated_count)
	if issues.is_empty():
		_on_play()
		return true
	open_panel()
	return false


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
	if panel != null:
		panel.visible = false


func set_tool(id: StringName) -> void:
	if start_tool != null:
		start_tool.set_active(id == &"start")
		stop_tool.set_active(id == &"stop")


func set_build_visible(on: bool) -> void:
	if start_tool != null:
		start_tool.set_build_visible(on)
		stop_tool.set_build_visible(on)


func tick(delta: float, mode: BuildSwitch.Mode) -> void:
	if budget != null:
		budget.tick(delta, _map, _generated_count)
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


## B/pad B: closes open dialogs first, then cancels the running tool.
func cancel_tool() -> void:
	if _maps.blocking():
		_maps.close()
		return
	if panel != null and panel.visible:
		close_panel()
		return
	if start_tool != null:
		start_tool.set_active(false)
		stop_tool.set_active(false)
	_run(_cancel_tool)


func _focus_root() -> Control:
	if _maps.blocking():
		return _maps.menu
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
	return start_tool.input(event) or stop_tool.input(event)


func _on_play() -> void:
	close_panel()
	_play.call()
