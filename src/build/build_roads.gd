class_name BuildRoads
extends RefCounted
## Road building in build mode: connects [RoadTool], [RoadEditor], [RoadStore], preview, bar,
## far stage and 2D plan. [BuildMode] passes input in and map changes out.

signal save_done(ok: bool, path: String)
## The map has no folder name yet; the menu should open "Save as".
signal need_name

var tool := RoadTool.new()
var editor := RoadEditor.new()
var store := RoadStore.new()
var bar := RoadBar.new()
var active := false
## Keeps traffic and citizens in step with the map.
var life := LifeFollow.new()
## Duration of the last lane network rebuild in ms.
var lanes_ms: float:
	get:
		return life.last_ms

var _map: MapData
var session: MapSession
var _scene: Node3D
var _far: FarStreets
var plans: Array[BuildPlan] = []
var _label := RoadLabel.new()
## To be set before [method setup]: UI and 2D plans.
var layer: CanvasLayer


func setup(
	map: MapData, scene: Node3D, city_life: CityLife, history: BuildHistory, far: FarStreets
) -> void:
	_map = map
	_scene = scene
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
	city_life.road.use_store(store, editor)
	life.setup(map, city_life, editor)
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
	bar.wire_names(tool)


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
	return store.is_ready() and life.is_settled() and not editor.is_busy()


## Every frame: finish the split, insert finished background jobs.
func process() -> void:
	store.poll()
	editor.process()
	if active:
		bar.kind_row.auto_underground(tool.goes_below())
		bar.show_drawing(tool.is_drawing())
	life.process(store.is_ready())


## Houses changed: the places people visit are sent anew once building pauses.
func places_changed(cells: HouseCells) -> void:
	life.places_changed(cells)


## Pointer moved ([world] already on the ground).
func motion(world: Vector2, shift: bool, height: float, screen: Vector2) -> void:
	if active and store.is_ready() and not editor.is_planning():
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


func restore(state: Dictionary, current: Dictionary) -> void:
	editor.restore(state, current)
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
	life.shutdown()


## Prepares the street graph in the background (started after every finished change).
func prepare_graph() -> void:
	life.prepare_graph()


## Rebuilds traffic lights, lane network, traffic and citizens if the network changed.
func rebuild_life() -> void:
	life.finish()
