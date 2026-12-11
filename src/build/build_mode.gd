class_name BuildMode
extends Node
## Build mode in the running game: B toggles between building and playing. While building,
## traffic and citizens rest and the build camera takes over; far stage, 2D plan,
## ground overlay and dock are active, plus the check panel and the start tool.

signal mode_changed(mode: BuildSwitch.Mode)

const START_HEIGHT := 500.0
const FOG_END := 9000.0

var mode: BuildSwitch.Mode = BuildSwitch.Mode.BAUEN
var map: MapData
var history := BuildHistory.new()
var cam: BuildCamera
var visuals := BuildVisuals.new()
var dock: BuildDock
var roads := BuildRoads.new()
var houses := BuildHouses.new()
var terrain := BuildTerrain.new()
var maps := MapBuildBridge.new()
var pointer := BuildPointer.new()
var plans := BuildPlans.new()
var b6 := BuildB6Wiring.new()
var input_handler := BuildInput.new()
var generated_count := 0
var game: GameSession
var last_switch_ms := 0.0

var _world: World
var _sv: SubViewport
var _scene3d: Node3D
var _life: CityLife
var _bird: DebugCamera
var _drive: DriveController
var _modes: PlayerModeSwitch
var _hint: Label
var _stat_t := 0.0
var _env: Environment
var _fog_end := 0.0
var _layer := CanvasLayer.new()


func _exit_tree() -> void:
	for n: Object in [roads, houses, terrain, maps]:
		n.shutdown()


func _ready() -> void:
	_world = get_parent() as World
	LoadReport.step("Fernstufe und Bau-Werkzeuge", 0.62)
	call_deferred(&"_setup")


func _setup() -> void:
	_sv = _world.get_node("PixelViewport/SubViewport") as SubViewport
	_scene3d = _sv.get_node("Scene3D") as Node3D
	_life = _scene3d.get_node("CityLife") as CityLife
	_bird = _scene3d.get_node("Camera3D") as DebugCamera
	_drive = _world.get_node("DriveController") as DriveController
	_modes = _world.get_node("PlayerModeSwitch") as PlayerModeSwitch
	_hint = _world.get_node("Hud/HintLabel") as Label
	_env = (_scene3d.get_node("NightEnvironment") as WorldEnvironment).environment
	_fog_end = _env.fog_depth_end
	map = MapSource.map_for(MapSource.LEGACY_PLAN)
	_build_nodes()
	maps.setup(map, history, _layer, dock)
	roads.session = maps.session
	roads.need_name.connect(maps.ask_save_as)
	history.changed.connect(
		func() -> void: dock.set_history(history.can_undo(), history.can_redo())
	)
	enter_build(true)
	_attach_game()


func _build_nodes() -> void:
	cam = BuildCamera.new()
	BuildSceneNodes.add(_scene3d, cam, "BuildCamera")
	var buildings := _scene3d.get_node("Buildings") as CityBuildings
	generated_count = buildings.placements.size()
	visuals.setup(_scene3d, map, _life, buildings)
	_layer.layer = 5
	add_child(_layer)
	dock = BuildDock.new()
	_layer.add_child(dock)
	dock.connect_all(
		[
			_request_play,
			undo,
			redo,
			toggle_plan,
			_toggle_areas,
			visuals.set_visible,
			_on_tool,
			maps.open,
			_request_check
		]
	)
	var ctx := BuildB6Context.new()
	ctx.map = map
	ctx.scene = _scene3d
	ctx.cam = cam
	ctx.sv = _sv
	ctx.layer = _layer
	ctx.dock = dock
	ctx.history = history
	ctx.maps = maps
	ctx.generated_count = generated_count
	ctx.play = WorldLoader.play.bind(self)
	ctx.toggle_mode = enter_build
	ctx.undo = undo
	ctx.redo = redo
	ctx.plan = toggle_plan
	ctx.cancel_tool = _cancel_tool
	b6.setup(ctx)
	roads.layer = _layer
	roads.plans = [plans.big, plans.mini]
	roads.setup(map, _scene3d, _life, history, visuals.far_streets)
	dock.add_extra(roads.bar)
	houses.setup(map, _scene3d, history, roads, visuals.far_tiles, _layer)
	var juice := BuildJuice.new()
	_scene3d.add_child(juice)
	houses.house.juice = juice
	houses.green.juice = juice
	roads.tool.committed.connect(
		func(_r: Dictionary) -> void: juice.pulse(cam.target, NeonPalette.NEON_CYAN, 10.0)
	)
	dock.add_extra(houses.bar)
	dock.add_child(houses.bar.browser)
	houses.bar.model_changed.connect(_on_house_model)
	houses.save_pressed.connect(roads.save)
	dock.save_pressed.connect(roads.save)
	dock.preview_pressed.connect(enter_preview)
	dock.catalog_item_chosen.connect(_on_catalog_item)
	terrain.setup(map, _scene3d, history, roads, houses, dock)
	pointer.setup(cam, _sv, roads, houses, terrain, visuals.overlay)
	plans.setup(map, _layer, cam)
	_setup_input()
	_sync_plans()


## Creates the game session (pause, save games); in play mode switches straight into the game.
func _attach_game() -> void:
	game = GameBoot.attach(self, _world, [_drive, _modes, _bird, _sv])


## Preview image of the chosen house model in the help box.
func _on_house_model(key: String) -> void:
	if dock.current_tool() == &"house":
		dock.tools.show_thumb(BuildHelp.thumb_of(key))


func _toggle_areas() -> void:
	visuals.toggle_areas()


## B: cancels the running tool (like Esc); BuildB6Wiring closes panels first.
func _cancel_tool() -> void:
	roads.set_active(false)
	roads.set_active(true)
	houses.set_tool(&"select")


func _on_tool(id: StringName) -> void:
	roads.set_active(id == &"street")
	houses.set_tool(id)
	terrain.set_active(id == &"terrain")
	b6.set_tool(id)


func _on_catalog_item(tool_id: StringName, key: String) -> void:
	match tool_id:
		&"street":
			roads.bar.select_class(key)
		&"house":
			houses.house.key = key
			dock.tools.show_thumb(BuildHelp.thumb_of(key))
		&"district":
			houses.house.quarter = key
		&"green":
			houses.green.species = [key]
			houses.green.mode = GreenTool.Mode.SINGLE
		&"terrain":
			terrain.bar.select_mode(int(key))


func _request_play() -> void:
	b6.request_play()


func _request_check() -> void:
	b6.request_check()


func enter_build(first: bool = false) -> void:
	if GameContext.play_only and not first:
		return
	var t0 := Time.get_ticks_usec()
	var spot := Vector2(map.bounds.get_center())
	var height := START_HEIGHT
	if not first:
		if _modes.mode != PlayerModeSwitch.Mode.VOGEL:
			_modes.call(&"_enter", PlayerModeSwitch.Mode.VOGEL)
		spot = Vector2(_bird.target.x, _bird.target.z)
		height = cam.height
	mode = BuildSwitch.Mode.BAUEN
	preview = false
	_set_play_processing(false)
	_env.fog_depth_end = FOG_END
	cam.active = true
	cam.make_current()
	cam.jump_to(spot, height)
	b6.set_build_visible(true)
	visuals.overlay.visible = true
	_layer.visible = true
	_hint.visible = false
	visuals.update(cam.height)
	_sync_plans()
	last_switch_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	mode_changed.emit(mode)


## Preview from the editor: bird's-eye view over the city without a player car.
## A left click puts a figure there; Esc goes back to the bird, B/Esc back to the editor.
var preview := false


func enter_preview() -> void:
	if mode == BuildSwitch.Mode.SPIELEN or maps.blocking():
		return
	preview = true
	enter_play()


## Left click in the preview's bird view: a figure appears at the clicked point.
func preview_click(screen: Vector2) -> bool:
	if not preview or mode != BuildSwitch.Mode.SPIELEN:
		return false
	if _modes.mode != PlayerModeSwitch.Mode.VOGEL:
		return false
	var from := _bird.project_ray_origin(screen)
	var dir := _bird.project_ray_normal(screen)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 5000.0)
	var res := _bird.get_world_3d().direct_space_state.intersect_ray(q)
	var hit := Vector2.ZERO
	if not res.is_empty():
		var p: Vector3 = res["position"]
		hit = Vector2(p.x, p.z)
	else:
		# No collider (e.g. flat ground without a body): ground plane y = 0.
		if absf(dir.y) < 0.0001:
			return false
		var t := -from.y / dir.y
		if t < 0.0:
			return false
		var p := from + dir * t
		hit = Vector2(p.x, p.z)
	_modes.put(hit, _bird.yaw + PI, PlayerModeSwitch.Mode.FUSS)
	return true


func enter_play() -> void:
	if mode == BuildSwitch.Mode.SPIELEN:
		return
	var t0 := Time.get_ticks_usec()
	var spot := cam.target
	terrain.flush()
	maps.save_now()
	b6.set_build_visible(false)
	roads.rebuild_life()
	mode = BuildSwitch.Mode.SPIELEN
	_env.fog_depth_end = _fog_end
	cam.active = false
	visuals.reset()
	visuals.overlay.visible = false
	_layer.visible = false
	_hint.visible = true
	_set_play_processing(true)
	_bird.auto_rotate = not preview
	_bird.jump_to(Vector3(spot.x, 0.0, spot.y))
	_bird.make_current()
	if preview:
		_modes.put(spot, 0.0, PlayerModeSwitch.Mode.VOGEL)
		_hint.text = "VORSCHAU · Klick: Figur absetzen · Esc: zurück zum Vogel · B: zurück zum Editor"
	else:
		BuildPlayer.put_car(map, _life, _drive, _modes, spot)
	last_switch_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	mode_changed.emit(mode)


func _set_play_processing(on: bool) -> void:
	BuildPlayer.set_processing(on, _life, [_drive, _modes, _bird])


func toggle_plan() -> void:
	plans.toggle()
	_sync_plans()


func undo() -> void:
	var state := history.undo()
	if not state.is_empty():
		b6.restore(state)
		_apply_state(state)


func redo() -> void:
	var state := history.redo()
	if not state.is_empty():
		b6.restore(state)
		_apply_state(state)


func _apply_state(state: Dictionary) -> void:
	if not houses.actions.is_busy() and not terrain.is_busy():
		houses.restore(roads, state)
		terrain.restore()


func _sync_plans() -> void:
	if cam != null:
		plans.sync(cam)


func _process(delta: float) -> void:
	terrain.process()
	if mode != BuildSwitch.Mode.BAUEN or cam == null:
		return
	roads.process()
	houses.process()
	visuals.update(cam.height)
	_sync_plans()
	b6.tick(delta, mode)
	_stat_t -= delta
	if b6.pad != null and b6.pad.status_ttl > 0.0:
		b6.pad.status_ttl = maxf(0.0, b6.pad.status_ttl - delta)
		return
	if _stat_t <= 0.0:
		_stat_t = 0.25
		dock.set_status(
			BuildStats.text(maps.title(), cam.height, BuildStats.draw_calls(_sv), visuals.stage.far)
		)


## Ctrl/Cmd+Z, +Y, +S before the GUI: a focused number field (radius, strength)
## would otherwise swallow them. Free text fields (map name) keep their own undo.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or mode != BuildSwitch.Mode.BAUEN:
		return
	if not (key.ctrl_pressed or key.meta_pressed):
		return
	if key.physical_keycode not in [KEY_Z, KEY_Y, KEY_S]:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is TextEdit or (focus is LineEdit and not (focus.get_parent() is SpinBox)):
		return
	if focus != null:
		focus.release_focus()
	if input_handler.handle(event, mode):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if input_handler.handle(event, mode):
		get_viewport().set_input_as_handled()


func _setup_input() -> void:
	input_handler.maps = maps
	input_handler.b6 = b6
	input_handler.pointer = pointer
	input_handler.roads = roads
	input_handler.houses = houses
	input_handler.terrain = terrain
	input_handler.cam = cam
	input_handler.play = _request_play
	input_handler.to_build = enter_build
	input_handler.check = _request_check
	input_handler.undo = undo
	input_handler.redo = redo
	input_handler.plan = toggle_plan
	input_handler.areas = _toggle_areas
	input_handler.overlay = visuals.set_visible
	input_handler.save = roads.save
	input_handler.fold = dock.tools.toggle_collapsed
	input_handler.preview = enter_preview
	input_handler.preview_click = preview_click
	input_handler.in_preview = func() -> bool: return preview
	input_handler.bird_view = func() -> bool: return _modes.mode == PlayerModeSwitch.Mode.VOGEL
	input_handler.overlay_on = visuals.overlay.visible
	input_handler.pick = func(e: InputEvent) -> bool:
		return BuildPick.try(e, dock, pointer, houses, roads)
