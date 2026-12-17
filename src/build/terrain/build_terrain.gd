class_name BuildTerrain
extends RefCounted
## Terrain in build mode: height brush, water, ground type and generator on the map's
## [HeightField]. A stroke shows the coarse tile image right away; at the end of the stroke streets
## (heights, slopes via [ConformedHeight]) and houses follow, the fine level comes in the background.
## Stored in map format v2 (`gelaende`); undo goes through [BuildHistory].

## Margin around the built-up area that the grid also covers, in m.
const MARGIN := 400.0
## Maximum number of street cells rebuilt right away (instead of in the background).
const QUICK_CELLS := 1
## Margin around the stroke in which houses are updated, in m.
const LIFT_REACH := 8.0
## From this area in m² on, the update goes through the [TerrainQueue].
const BIG_AREA := 600000.0

var field: HeightField
var brush := TerrainBrush.new()
var view := TerrainView.new()
var follow := TerrainFollow.new()
var gen := TerrainGenerator.new()
var queue := TerrainQueue.new()
var encoder := TerrainEncodeJob.new()
var bar := TerrainBar.new()
var active := false
var warnings: Array[String] = []
## Duration of the last stroke until the instant preview (stamp + coarse tile) in ms.
var last_stamp_ms := 0.0
## Duration from stroke end until streets/houses are visibly updated, in ms.
var last_follow_ms := 0.0

var _map: MapData
var _history: BuildHistory
var _roads: BuildRoads
var _houses: BuildHouses
var _down := false
var _last := Vector2.ZERO
var _pos := Vector2.ZERO
var _touch := Rect2()
var _has_touch := false
var _before := {}
var _synced := {}
var _gen_before := {}


func setup(
	map: MapData,
	scene: Node3D,
	history: BuildHistory,
	roads: BuildRoads,
	houses: BuildHouses,
	dock: BuildDock
) -> void:
	_map = map
	_history = history
	_roads = roads
	_houses = houses
	field = TerrainCodec.decode(map.terrain) if not map.terrain.is_empty() else null
	if field == null:
		field = HeightField.create(map.bounds.grow(MARGIN))
	brush.field = field
	view.field = field
	follow.field = field
	scene.add_child(view)
	dock.add_extra(bar)
	bar.generate_pressed.connect(generate)
	bar.save_pressed.connect(roads.save)
	roads.editor.rebuilt.connect(func(_t: Array, lines: Array) -> void: on_roads_rebuilt(lines))
	bar.brush_changed.connect(brush.configure)
	_synced = map.terrain
	if not map.terrain.is_empty():
		_apply_everything()


func set_active(on: bool) -> void:
	active = on
	bar.visible = on
	_down = false
	if on:
		bar.emit_now()


func is_busy() -> bool:
	return gen.is_running() or not queue.is_empty() or encoder.is_running()


## The map's `terrain` was written from [member field] (water tool): nothing to reload.
func mark_synced() -> void:
	_synced = _map.terrain


## Pointer moved: [param hit] is the hit on the ground plane; on hills it is moved along the
## ray onto the terrain so the brush stays under the mouse.
func motion_cam(cam: Camera3D, screen: Vector2, hit: Vector2) -> void:
	_pos = TerrainBrush.on_surface(field, cam, screen, hit) if follow.active else hit


func press() -> bool:
	if not active or is_busy():
		return false
	_before = MapState.capture(_map)
	_down = true
	view.hold = true
	_has_touch = false
	brush.target = field.height_at(_pos.x, _pos.y)
	brush.locked = TerrainBrush.road_mask(field, _roads.editor.plan)
	_last = _pos
	_stamp(_pos)
	return true


func release() -> void:
	if not _down:
		return
	_down = false
	var t0 := Time.get_ticks_usec()
	encoder.start(field)
	if _has_touch:
		_changed(_touch, _pos)
	last_follow_ms = float(Time.get_ticks_usec() - t0) / 1000.0


func input(event: InputEvent) -> bool:
	if not active:
		return false
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			return press()
		release()
		return false
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and not key.ctrl_pressed:
		var i := key.physical_keycode - KEY_1
		if i >= 0 and i < TerrainBar.MODES.size():
			bar.select_mode(i)
			return true
	return false


## Every frame (also while playing): continues the stroke, inserts background tasks.
func process() -> void:
	view.process()
	if encoder.is_done():
		flush()
	if not queue.is_empty():
		queue.run()
		bar.set_progress(queue.progress())
	if gen.is_running():
		bar.set_progress(gen.progress())
		if gen.is_done():
			_finish_generate()
	if _down and _pos != _last:
		var gap := maxf(brush.radius * 0.35, 4.0)
		var steps := maxi(1, ceili(_last.distance_to(_pos) / gap))
		var from := _last
		for k: int in range(1, steps + 1):
			_stamp(from.lerp(_pos, float(k) / steps))
		_last = _pos


func _stamp(p: Vector2) -> void:
	var t0 := Time.get_ticks_usec()
	var box := brush.stamp(p)
	if box.size.x <= 0:
		return
	var r := Rect2(
		field.origin + Vector2(box.position) * field.cell, Vector2(box.size) * field.cell
	)
	_touch = _touch.merge(r) if _has_touch else r
	_has_touch = true
	follow.active = true
	view.refresh(field.take_dirty())
	last_stamp_ms = float(Time.get_ticks_usec() - t0) / 1000.0


## Starts the generator for the whole map (background, with progress).
func generate(params: Dictionary) -> void:
	if gen.is_running() or _down:
		return
	_gen_before = MapState.capture(_map)
	gen.seed_value = int(params.get("seed", 1))
	gen.hills = float(params.get("huegel", 0.5))
	gen.mountains = float(params.get("berge", 0.3))
	gen.valleys = float(params.get("taeler", 0.4))
	gen.start(field)


func _finish_generate() -> void:
	gen.finish()
	bar.set_progress(1.0)
	_map.terrain = TerrainCodec.encode(field)
	_synced = _map.terrain
	_history.record("Gelände erzeugen", _gen_before, MapState.capture(_map))
	follow.active = true
	field.take_dirty()
	_changed(field.area(), field.area().get_center())


## Streets were rebuilt: recomputes slopes around the changed [lines] (xz).
func on_roads_rebuilt(lines: Array) -> void:
	if follow.active:
		view.fine_plan = _roads.editor.plan
		view.mark_fine_lines(lines)


## Undo/redo: reloads the grid from the map if the terrain differs.
func restore() -> void:
	flush()
	if _map.terrain == _synced:
		return
	_synced = _map.terrain
	var f := TerrainCodec.decode(_map.terrain) if not _map.terrain.is_empty() else null
	var old := field.heights.duplicate()
	if f == null:
		f = HeightField.create(field.area(), field.cell)
	field.copy_from(f)
	follow.active = not _map.terrain.is_empty()
	var box := field.diff_box(old)
	var first := box.size == Vector2(-1, -1)
	field.take_dirty()
	if first:
		view.refresh_all()
		return
	view.refresh(field.tiles_in(box.grow(field.cell)))
	_changed(box.grow(field.cell), box.get_center())


## Adapts streets and houses in area [area] to the terrain. Large areas (generator, whole
## map) go through the [TerrainQueue], small ones (brush) right away.
func _changed(area: Rect2, near: Vector2) -> void:
	var editor := _roads.editor
	var on := follow.active
	editor.follow = follow
	editor.ground = field if on else GroundHeight.new()
	_roads.set_far_ground(field if on else null)
	_houses.cells.ground = field if on else null
	if area.get_area() > BIG_AREA:
		_enqueue(area)
		return
	_houses.cells.lift_area(area.grow(LIFT_REACH))
	_houses.cells.flush()
	_follow_roads(area, near, QUICK_CELLS)
	view.hold = false
	view.refresh(field.take_dirty())


func _follow_roads(area: Rect2, near: Vector2, quick_n: int) -> void:
	_roads.editor.terrain_changed(near, quick_n, area)
	view.fine_plan = _roads.editor.plan
	_roads.prepare_graph()
	warnings = TerrainFollow.warnings(_roads.editor.plan)
	bar.set_warning(warnings)


## Large change: tiles and house cells one after another, streets last.
func _enqueue(area: Rect2) -> void:
	view.hold = true
	var n := field.tile_count()
	for z: int in n.y:
		for x: int in n.x:
			var t := Vector2i(x, z)
			if field.tile_rect(t).intersects(area):
				queue.add(func() -> void: view.refresh([t]))
	var cell := CityBuildings.CELL
	for cz: int in range(floori(area.position.y / cell), ceili(area.end.y / cell)):
		for cx: int in range(floori(area.position.x / cell), ceili(area.end.x / cell)):
			var r := Rect2(Vector2(cx, cz) * cell, Vector2.ONE * cell)
			queue.add(
				func() -> void:
					_houses.cells.lift_area(r)
					_houses.cells.flush()
			)
	queue.add(
		func() -> void:
			_follow_roads(area, area.get_center(), 0)
			view.hold = false
	)


## Loaded map with terrain: puts everything onto the terrain once.
func _apply_everything() -> void:
	follow.set_field(field)
	_changed(field.area(), field.area().get_center())


## Finishes encoding the last stroke: map and history get the new state.
func flush() -> void:
	if not encoder.is_running():
		return
	_map.terrain = encoder.finish()
	_synced = _map.terrain
	_history.record("Gelände", _before, MapState.capture(_map))


func shutdown() -> void:
	encoder.abandon()
	gen.abandon()
	queue.clear()
	view.shutdown()
