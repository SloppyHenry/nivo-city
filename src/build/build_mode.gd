class_name BuildMode
extends Node
## Bau-Modus im laufenden Spiel (B2): hängt als Kind an der Welt ([World]) und schaltet per
## Taste B zwischen Bauen und Spielen um, ohne die Szene neu zu laden. Im Bauen ruhen
## Bürger:innen und Verkehr, die [BuildCamera] übernimmt, Fernstufe, 2D-Plan, Boden-Überlagerung
## und Dock sind aktiv. Im Spielen ist alles wie im normalen Spiel.

signal mode_changed(mode: BuildSwitch.Mode)

## Starthöhe der Bau-Kamera in m.
const START_HEIGHT := 500.0
const MINI_SIZE := Vector2(150.0, 100.0)
## Ende des Tiefen-Nebels in der Bau-Ansicht in m (die ganze Karte soll klar sichtbar sein).
const FOG_END := 9000.0

var mode: BuildSwitch.Mode = BuildSwitch.Mode.BAUEN
var map: MapData
var history := BuildHistory.new()
var cam: BuildCamera
var far_tiles: FarTiles
var far_streets: FarStreets
var stage := FarStage.new()
var overlay: GroundOverlay
var dock: BuildDock
var roads := BuildRoads.new()
var houses := BuildHouses.new()
var terrain := BuildTerrain.new()
## Dauer des letzten Umschaltens in ms (für Messung).
var last_switch_ms := 0.0

var _world: World
var _sv: SubViewport
var _scene3d: Node3D
var _life: CityLife
var _bird: DebugCamera
var _drive: DriveController
var _modes: PlayerModeSwitch
var _plan_big: BuildPlan
var _plan_mini: BuildPlan
var _hint: Label
var _layer := CanvasLayer.new()
var _stat_t := 0.0
var _areas_on := false
var _env: Environment
var _fog_end := 0.0


func _exit_tree() -> void:
	roads.shutdown()
	houses.shutdown()
	terrain.shutdown()


func _ready() -> void:
	_world = get_parent() as World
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
	if map == null:
		map = MapStore.load_map(MapSource.NEONTAL_DIR)
	_build_nodes()
	history.changed.connect(
		func() -> void: dock.set_history(history.can_undo(), history.can_redo())
	)
	enter_build(true)


func _build_nodes() -> void:
	cam = BuildCamera.new()
	cam.name = "BuildCamera"
	_scene3d.add_child(cam)
	far_tiles = FarTiles.new()
	far_tiles.name = "FarTiles"
	_scene3d.add_child(far_tiles)
	var buildings := _scene3d.get_node("Buildings") as CityBuildings
	far_tiles.build(buildings.placements)
	far_streets = FarStreets.new()
	far_streets.name = "FarStreets"
	_scene3d.add_child(far_streets)
	far_streets.build(map)
	stage.setup(buildings, _life, far_tiles, far_streets)
	overlay = GroundOverlay.new()
	overlay.name = "GroundOverlay"
	_scene3d.add_child(overlay)
	overlay.build(map)
	_layer.layer = 5
	add_child(_layer)
	_plan_big = _make_plan(false)
	_plan_big.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12
	)
	_plan_big.visible = false
	_plan_mini = _make_plan(true)
	_plan_mini.custom_minimum_size = MINI_SIZE
	_plan_mini.size = MINI_SIZE
	_plan_mini.position = Vector2(6.0, 6.0)
	dock = BuildDock.new()
	_layer.add_child(dock)
	dock.play_pressed.connect(enter_play)
	dock.undo_pressed.connect(undo)
	dock.redo_pressed.connect(redo)
	dock.plan_toggled.connect(toggle_plan)
	dock.areas_toggled.connect(_toggle_areas)
	dock.overlay_toggled.connect(func(on: bool) -> void: overlay.visible = on)
	dock.tool_selected.connect(_on_tool)
	roads.layer = _layer
	roads.plans = [_plan_big, _plan_mini]
	roads.setup(map, _scene3d, _life, history, far_streets)
	dock.add_extra(roads.bar)
	houses.setup(map, _scene3d, history, roads, far_tiles, _layer)
	dock.add_extra(houses.bar)
	houses.save_pressed.connect(roads.save)
	terrain.setup(map, _scene3d, history, roads, houses, dock)


func _on_tool(id: StringName) -> void:
	roads.set_active(id == &"street")
	houses.set_tool(id)
	terrain.set_active(id == &"terrain")


func _make_plan(is_mini: bool) -> BuildPlan:
	var p := BuildPlan.new()
	p.setup(map, is_mini)
	p.plan_clicked.connect(func(w: Vector2) -> void: cam.fly_to(w))
	_layer.add_child(p)
	return p


## In den Bau-Modus wechseln (Bürger:innen und Verkehr ruhen, Bau-Kamera aktiv).
func enter_build(first: bool = false) -> void:
	var t0 := Time.get_ticks_usec()
	var spot := Vector2(map.bounds.get_center())
	var height := START_HEIGHT
	if not first:
		if _modes.mode != PlayerModeSwitch.Mode.VOGEL:
			_modes.call(&"_enter", PlayerModeSwitch.Mode.VOGEL)
		spot = Vector2(_bird.target.x, _bird.target.z)
		height = cam.height
	mode = BuildSwitch.Mode.BAUEN
	_set_play_processing(false)
	_env.fog_depth_end = FOG_END
	cam.active = true
	cam.make_current()
	cam.jump_to(spot, height)
	overlay.visible = true
	_layer.visible = true
	_hint.visible = false
	stage.update(cam.height, true)
	_sync_plans()
	last_switch_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	mode_changed.emit(mode)


## Zum Spielen wechseln: Fahrzeug an den Kamerapunkt, normale Fahr-Ansicht.
func enter_play() -> void:
	if mode == BuildSwitch.Mode.SPIELEN:
		return
	var t0 := Time.get_ticks_usec()
	var spot := cam.target
	roads.rebuild_life()
	mode = BuildSwitch.Mode.SPIELEN
	_env.fog_depth_end = _fog_end
	cam.active = false
	stage.reset()
	overlay.visible = false
	_layer.visible = false
	_hint.visible = true
	_set_play_processing(true)
	_bird.target = Vector3(spot.x, 0.0, spot.y)
	_bird.make_current()
	BuildPlayer.put_car(map, _life, _drive, _modes, spot)
	last_switch_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	mode_changed.emit(mode)


## Bürger:innen, Verkehr, Fahrsteuerung und Vogelkamera an/aus.
func _set_play_processing(on: bool) -> void:
	BuildPlayer.set_processing(on, _life, [_drive, _modes, _bird])


func _toggle_areas() -> void:
	_areas_on = not _areas_on
	overlay.set_areas_visible(_areas_on)


func toggle_plan() -> void:
	_plan_big.visible = not _plan_big.visible
	_plan_mini.visible = not _plan_big.visible
	_sync_plans()


func undo() -> void:
	if not houses.actions.is_busy() and not terrain.is_busy():
		houses.restore(roads, history.undo())
		terrain.restore()


func redo() -> void:
	if not houses.actions.is_busy() and not terrain.is_busy():
		houses.restore(roads, history.redo())
		terrain.restore()


func _sync_plans() -> void:
	for p: BuildPlan in [_plan_big, _plan_mini]:
		p.set_camera(cam.target, cam.yaw, cam.height)


func _process(delta: float) -> void:
	terrain.process()
	if mode != BuildSwitch.Mode.BAUEN or cam == null:
		return
	roads.process()
	houses.process()
	stage.update(cam.height, true)
	_sync_plans()
	_stat_t -= delta
	if _stat_t <= 0.0:
		_stat_t = 0.25
		dock.set_status(_status_text())


func _status_text() -> String:
	return BuildStats.text(map.map_name, cam.height, BuildStats.draw_calls(_sv), stage.far)


func _unhandled_input(event: InputEvent) -> void:
	if cam == null:
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_B:
			get_viewport().set_input_as_handled()
			if BuildSwitch.toggled(mode) == BuildSwitch.Mode.SPIELEN:
				enter_play()
			else:
				enter_build()
			return
		if mode == BuildSwitch.Mode.BAUEN and _build_key(key):
			get_viewport().set_input_as_handled()
			return
	if mode == BuildSwitch.Mode.BAUEN:
		if roads.input(event) or houses.input(event) or terrain.input(event):
			get_viewport().set_input_as_handled()
			return
		_on_mouse(event)
		cam.handle_input(event)


## Tab, G, Strg+Z, Strg+Y; true, wenn behandelt.
func _build_key(key: InputEventKey) -> bool:
	var ctrl := key.ctrl_pressed or key.meta_pressed
	match key.physical_keycode:
		KEY_TAB:
			toggle_plan()
		KEY_G:
			overlay.visible = not overlay.visible
		KEY_V:
			_toggle_areas()
		KEY_Z:
			if not ctrl:
				return false
			if key.shift_pressed:
				redo()
			else:
				undo()
		KEY_Y:
			if not ctrl:
				return false
			redo()
		_:
			return false
	return true


## Pinselkreis-Platzhalter folgt der Maus auf dem Boden.
func _on_mouse(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm == null:
		return
	var k := Vector2(_sv.size) / get_viewport().get_visible_rect().size
	var hit: Variant = cam.ground_point(mm.position * k)
	if hit != null:
		roads.motion(hit, mm.shift_pressed, cam.height, mm.position)
		houses.motion(hit, mm.alt_pressed, mm.position)
		terrain.motion_cam(cam, mm.position * k, hit)
	var ring := terrain.brush.radius if terrain.active else 12.0
	overlay.set_brush(Vector2.ZERO if hit == null else hit, 0.0 if hit == null else ring)
