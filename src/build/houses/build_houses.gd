class_name BuildHouses
extends RefCounted
## Houses, districts and greenery in build mode: connects [HouseCells], [HouseSync],
## [HouseActions], the tools, preview and bar. [BuildMode] passes input in,
## undo/redo goes through [method restore].

signal save_pressed

const TOOLS: Array[StringName] = [&"house", &"district", &"green"]

var cells := HouseCells.new()
var sync := HouseSync.new()
var actions := HouseActions.new()
var blocks := HouseBlocks.new()
var resettle := HouseResettle.new()
var house := HouseTool.new()
var green := GreenTool.new()
var bar := HouseBar.new()
var preview := HousePreview.new()
var label := RoadLabel.new()
var active := false
## The demolish tool needs the blocks too ([BuildDemolish]).
var keep_blocks := false
var _warmed := false
var tool_id := &""

## Models still being loaded into memory (a few ms per frame, see [method warm]).
var _warm: Array[String] = []
var _editor: RoadEditor
var _map: MapData


func setup(
	map: MapData, scene: Node3D, history: BuildHistory, roads: BuildRoads, layer: CanvasLayer
) -> void:
	var editor := roads.editor
	var hider := roads.tool.hider
	_map = map
	_editor = editor
	var city := scene.get_node("Buildings") as CityBuildings
	cells.hider = hider
	cells.setup(city)
	sync.setup(cells, map, city)
	resettle.setup(map, editor, sync, history)
	roads.life.trees = StreetTreeFollow.new(map, cells)
	sync.changed.connect(roads.places_changed.bind(cells))
	sync.applied.connect(func() -> void: CityNeon.refresh_shops(scene, city.placements))
	sync.applied.connect(func() -> void: roads.life.houses_shown(city.placements))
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
	green.set_preset("park")
	bar.visible = false
	bar.config_changed.connect(_on_config)
	bar.action_pressed.connect(func(name: StringName) -> void: act(name, 0))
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
	bar.show_section(str(id))
	if _warm.is_empty() and not _warmed:
		_warmed = true
		warm(house.quarter)


## Every frame: updates blocks if the street network changed.
func process() -> void:
	if GameContext.play_only:  # a game that loads: nobody builds here
		return
	_warm_step()
	actions.process()
	resettle.process(actions.is_busy())
	if not _editor.is_planning():
		actions.band_cache.request(_editor.plan, _editor.edits)
	if not active and not keep_blocks:
		return
	if not _editor.is_planning():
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
	return false


func _release() -> void:
	green.release()
	house.release()


## Tool actions of [ToolKeys].
func act(name: StringName, arg: int) -> bool:
	match name:
		&"mode":
			return bar.pick_mode(tool_id, arg)
		&"turn":
			return _turn(arg == 1)
		&"reroll":
			return tool_id == &"district" and house.reroll()
		&"cancel":
			var was := green.is_drawing() or house.is_painting()
			green.cancel()
			house.cancel()
			return was
	return tool_id == &"green" and _green_act(name, arg)


func _green_act(name: StringName, arg: int) -> bool:
	match name:
		&"size":
			return bar.nudge_size(arg)
		&"finish", &"back":
			return green.drop_line()
		&"all":
			return green.mode == GreenTool.Mode.AREA and green.fill_area() >= 0
	return false


func _turn(fine: bool) -> bool:
	if tool_id == &"house":
		house.rotate_step(fine)
		return true
	if tool_id == &"green" and green.mode == GreenTool.Mode.SINGLE:
		green.rotate_step(fine)
		return true
	return false


## Undo/redo: brings map and scene to [param state]. Only if nodes or segments
## differ does [param roads] rebuild the street network (otherwise the street change
## counter would not hold still and bands, blocks and lane network would be recomputed).
func restore(roads: BuildRoads, state: Dictionary) -> void:
	if state.is_empty():
		return
	var current := MapState.capture(_map)
	var same := func(key: String) -> bool: return current[key] == state.get(key, current[key])
	if not (same.call("nodes") and same.call("segments") and same.call("plazas")):
		roads.restore(state, current)
	else:
		MapState.restore(_map, state)
	sync.apply(current, state)


func _on_config(cfg: Dictionary) -> void:
	house.key = str(cfg.get("key", ""))
	house.swap_mode = bool(cfg.get("swap", false))
	var new_mode := int(cfg.get("green_mode", 1)) as GreenTool.Mode
	if new_mode != green.mode:
		green.cancel()
	green.mode = new_mode
	green.density = float(cfg.get("dichte", 2.0))
	green.variety = float(cfg.get("vielfalt", 50.0))
	green.radius = float(cfg.get("radius", 12.0))
	var preset := str(cfg.get("preset", "park"))
	green.preset = preset
	var keys: Array = (GreeneryGenerator.PRESETS[preset] as Dictionary)["mix"].keys()
	var object := str(cfg.get("object", ""))
	if not object.is_empty():
		keys = [object]
	green.species.assign(keys)


## Finishes all background tasks (when leaving build mode or quitting).
func shutdown() -> void:
	actions.shutdown()
	resettle.shutdown()
	blocks.shutdown()
