class_name BuildHouses
extends RefCounted
## Houses, districts, greenery and demolition in build mode: connects [HouseCells], [HouseSync],
## [HouseActions], the tools, preview and bar. [BuildMode] passes input in,
## undo/redo goes through [method restore].

signal save_pressed

const TOOLS: Array[StringName] = [&"house", &"district", &"green", &"demolish"]

var cells := HouseCells.new()
var sync := HouseSync.new()
var actions := HouseActions.new()
var blocks := HouseBlocks.new()
var house := HouseTool.new()
var green := GreenTool.new()
var bar := HouseBar.new()
var preview := HousePreview.new()
var label := RoadLabel.new()
var active := false
var _warmed := false
var tool_id := &""

## Models still being loaded into memory (a few ms per frame, see [method warm]).
var _warm: Array[String] = []
var _editor: RoadEditor
var _map: MapData


func setup(
	map: MapData,
	scene: Node3D,
	history: BuildHistory,
	roads: BuildRoads,
	far: FarTiles,
	layer: CanvasLayer
) -> void:
	var editor := roads.editor
	var hider := roads.tool.hider
	_map = map
	_editor = editor
	var city := scene.get_node("Buildings") as CityBuildings
	cells.hider = hider
	cells.setup(city, far)
	sync.setup(cells, map, city)
	sync.changed.connect(roads.places_changed.bind(cells))
	actions.setup(map, history, cells, sync, editor)
	preview.name = "HousePreview"
	preview.cells = cells
	scene.add_child(preview)
	layer.add_child(label)
	for t: Object in [house, green]:
		t.set("actions", actions)
		t.set("cells", cells)
		t.set("preview", preview)
		t.set("label", label)
	house.blocks = blocks
	house.streets = RoadDemolish.new()
	house.streets.editor = editor
	green.set_preset("park")
	bar.visible = false
	bar.config_changed.connect(_on_config)
	bar.reroll_pressed.connect(func() -> void: house.reroll())
	bar.save_pressed.connect(save_pressed.emit)
	blocks.request(editor.plan, editor.edits)
	actions.band_cache.request(editor.plan, editor.edits)


func set_tool(id: StringName) -> void:
	house.cancel()
	green.cancel()
	active = TOOLS.has(id)
	tool_id = id if active else &""
	if not active:
		bar.show_section("")
		return
	match id:
		&"house":
			house.set_tool(HouseTool.Tool.HOUSE)
		&"district":
			house.set_tool(HouseTool.Tool.DISTRICT)
		&"demolish":
			house.set_tool(HouseTool.Tool.DEMOLISH)
	bar.show_section(str(id))
	if _warm.is_empty() and not _warmed:
		_warmed = true
		warm(house.quarter)


## Every frame: updates blocks if the street network changed.
func process() -> void:
	_warm_step()
	actions.process()
	actions.band_cache.request(_editor.plan, _editor.edits)
	if not active:
		return
	blocks.request(_editor.plan, _editor.edits)
	blocks.poll()


## Queues the models of [param quarter] and then all others for preloading.
func warm(quarter: String) -> void:
	_warm.clear()
	for q: String in [quarter, ""]:
		for k: String in HouseCatalog.keys_of(q):
			if not _warm.has(k):
				_warm.append(k)
	_warm.reverse()


func _warm_step() -> void:
	var t0 := Time.get_ticks_usec()
	while not _warm.is_empty() and Time.get_ticks_usec() - t0 < 5000:
		var k: String = _warm.pop_back()
		BuildingAssets.near_mesh(k)
		BuildingAssets.far_mesh(k)


func motion(world: Vector2, alt: bool, screen: Vector2) -> void:
	if not active:
		return
	if tool_id == &"green":
		green.motion(world, screen, alt)
	else:
		house.motion(world, alt, screen)


## Tool input; true if handled.
func input(event: InputEvent) -> bool:
	if not active:
		return false
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			return green.press() if tool_id == &"green" else house.press()
		_release()
		return false
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and not key.ctrl_pressed:
		return _key(key.physical_keycode)
	return false


func _release() -> void:
	green.release()
	house.release()


func _key(code: Key) -> bool:
	match code:
		KEY_R:
			house.rotate_step()
		KEY_N:
			house.reroll()
		KEY_ESCAPE:
			house.cancel()
			green.cancel()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			if tool_id != &"green" or code - KEY_1 >= HouseBar.green_modes().size():
				return false
			bar.select_green_mode(code - KEY_1)
		KEY_F:
			if tool_id != &"green" or green.mode != GreenTool.Mode.AREA:
				return false
			green.fill_area()
		_:
			return false
	return true


## Undo/redo: brings map and scene to [param state]. Only if nodes or segments
## differ does [param roads] rebuild the street network (otherwise the street change
## counter would not hold still and bands, blocks and lane network would be recomputed).
func restore(roads: BuildRoads, state: Dictionary) -> void:
	if state.is_empty():
		return
	var current := MapState.capture(_map)
	if current["nodes"] != state["nodes"] or current["segments"] != state["segments"]:
		roads.restore(state)
	else:
		MapState.restore(_map, state)
	sync.apply(current, state)


func _on_config(cfg: Dictionary) -> void:
	if cfg.has("district_quarter"):
		house.quarter = str(cfg["district_quarter"])
		return
	house.key = str(cfg.get("key", ""))
	house.swap_mode = bool(cfg.get("swap", false))
	if tool_id == &"district" and house.quarter.is_empty():
		house.quarter = str(cfg.get("quarter", ""))
	green.mode = int(cfg.get("green_mode", 1)) as GreenTool.Mode
	green.density = float(cfg.get("dichte", 2.0))
	green.variety = float(cfg.get("vielfalt", 50.0))
	green.radius = float(cfg.get("radius", 12.0))
	var preset := str(cfg.get("preset", "park"))
	green.preset = preset
	var keys: Array = (GreeneryGenerator.PRESETS[preset] as Dictionary)["mix"].keys()
	var object := str(cfg.get("object", ""))
	if not object.is_empty():
		keys = [object]
		if StreetFurnitureSnap.applies(object):
			green.mode = GreenTool.Mode.SINGLE if green.mode == GreenTool.Mode.BRUSH else green.mode
	green.species.assign(keys)


## Finishes all background tasks (when leaving build mode or quitting).
func shutdown() -> void:
	actions.shutdown()
	blocks.shutdown()
