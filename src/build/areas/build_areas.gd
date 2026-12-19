class_name BuildAreas
extends RefCounted
## Zones, special places and further player starts in the map editor: hangs the tools "Zonen"
## and "Orte" plus the start bar into the dock, turns mouse and gamepad clicks into ground
## points for [ZoneTool], [PlaceTool] and [StartsTool], draws everything ([AreaView]) and
## shows the selection in the properties. Wired through [BuildB6Wiring].

## A start changed (main start marker of [PlayerStartTool] must follow).
signal starts_changed

var zones := ZoneTool.new()
var places := PlaceTool.new()
var starts := StartsTool.new()
## Button actions of the bars ([AreaActions]).
var act := AreaActions.new()
var view := AreaView.new()
var zone_bar := AreaBar.new("ZonenLeiste")
var place_bar := AreaBar.new("OrteLeiste")
var start_bar := AreaBar.new("StartLeiste")
var map: MapData
var tool: StringName = &"select"
var status := ""

var _cam: BuildCamera
var _sv: SubViewport
var _dock: BuildDock
var _held := false
var _cursor := Vector2.ZERO
var _build_visible := true


func setup(ctx: BuildB6Context, ground: Callable) -> void:
	map = ctx.map
	act.a = self
	_cam = ctx.cam
	_sv = ctx.sv
	_dock = ctx.dock
	for t: Object in [zones, places, starts]:
		t.set(&"map", ctx.map)
		t.set(&"history", ctx.history)
		t.connect(&"changed", refresh)
		t.connect(&"message", _say)
	starts.changed.connect(starts_changed.emit)
	view.ground = ground
	ctx.scene.add_child(view)
	_dock.set_tool_bar(&"zones", zone_bar)
	_dock.set_tool_bar(&"places", place_bar)
	_dock.set_tool_bar(&"start", start_bar)
	for b: AreaBar in [zone_bar, place_bar, start_bar]:
		b.name_submitted.connect(_rename)
	refresh()


func set_tool(id: StringName) -> void:
	if id != tool:
		zones.cancel()
		places.cancel()
		_dock.props.close()
	tool = id
	zone_bar.visible = id == &"zones"
	place_bar.visible = id == &"places"
	start_bar.visible = id == &"start"
	status = str(BuildHelp.TEXTS.get(id, ""))
	refresh()


func set_build_visible(on: bool) -> void:
	_build_visible = on
	view.visible = on


## Undo/redo: the map holds the restored state; selections that no longer exist go.
func restore(_state: Dictionary) -> void:
	zones.sel = mini(zones.sel, map.zones.size() - 1)
	zones.corner = -1
	places.sel = mini(places.sel, map.places.size() - 1)
	starts.sel = mini(starts.sel, MapStarts.all(map).size() - 1)
	refresh()


## Mouse and gamepad events while building; true if used up.
func handle_input(event: InputEvent) -> bool:
	if not tool in [&"zones", &"places", &"start"]:
		return false
	if event is InputEventMouseMotion:
		var p: Variant = _ground((event as InputEventMouseMotion).position)
		if p != null:
			_cursor = p
			if tool == &"zones":
				zones.motion(_cursor, _held)
			_draw_draft()
		return false
	var mb := event as InputEventMouseButton
	if mb != null:
		return _button(mb)
	var key := event as InputEventKey
	return key != null and key.pressed and not key.echo and _key(key)


func _button(mb: InputEventMouseButton) -> bool:
	if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
		return finish()
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not mb.pressed:
		var was := _held
		_held = false
		zones.release()
		return was and tool == &"zones"
	var p: Variant = _ground(mb.position)
	if p == null:
		return false
	_cursor = p
	_pick_scale()
	match tool:
		&"zones":
			_held = true
			zones.press(_cursor)
		&"places":
			places.press(_cursor)
		&"start":
			return starts.press(_cursor)
	return true


func _key(key: InputEventKey) -> bool:
	if key.shift_pressed:
		return _shift_key(key.physical_keycode - KEY_1)
	match key.physical_keycode:
		KEY_ENTER, KEY_KP_ENTER:
			return finish()
		KEY_BACKSPACE:
			return back()
		KEY_DELETE:
			return delete()
		KEY_ESCAPE:
			return _escape()
	return false


## Shift+1–3 zone modes, Shift+1–6 place kinds.
func _shift_key(i: int) -> bool:
	if tool == &"zones" and i >= 0 and i < ZoneTool.MODE_NAMES.size():
		act.zone_mode(i)
		return true
	if tool == &"places" and i >= 0 and i < MapPlaces.KINDS.size():
		act.place_kind(MapPlaces.KINDS[i])
		return true
	return false


func _escape() -> bool:
	var drawing := not zones.draft.is_empty() or not places.draft.is_empty()
	zones.cancel()
	places.cancel()
	return drawing


## Pick distances grow with the camera height (a corner stays clickable from far above).
func _pick_scale() -> void:
	var r := clampf(_cam.height * 0.02, 3.0, 40.0) if _cam != null else 4.0
	zones.pick = r
	places.pick = r
	starts.pick = maxf(r, 6.0)


func _ground(screen: Vector2) -> Variant:
	if _cam == null or _sv == null:
		return null
	var k := Vector2(_sv.size) / _sv.get_tree().root.get_visible_rect().size
	return _cam.ground_point(screen * k)


func _draw_draft() -> void:
	var d := (
		zones.draft
		if tool == &"zones"
		else places.draft if tool == &"places" else PackedVector2Array()
	)
	view.show_draft(d, _cursor, NeonPalette.NEON_CYAN)


func _say(text: String) -> void:
	status = text
	if _dock != null:
		_dock.set_status(text)


## Redraws the view, the bar of the active tool and the properties of the selection.
func refresh() -> void:
	var sel := {}
	match tool:
		&"zones":
			sel = {"kind": "zone", "index": zones.sel}
			AreaRows.zone(self)
		&"places":
			sel = {"kind": "place", "index": places.sel}
			AreaRows.place(self)
		&"start":
			sel = {"kind": "start", "index": starts.sel}
			AreaRows.start(self)
	view.refresh(map, sel)
	view.visible = _build_visible
	_draw_draft()
	_props()


func _props() -> void:
	if _dock == null:
		return
	var rows := AreaRows.props(self)
	if rows.is_empty():
		if tool in [&"zones", &"places", &"start"]:
			_dock.props.close()
		return
	var title: String = {&"zones": "Zone", &"places": "Ort", &"start": "Spielerstart"}[tool]
	_dock.props.open(title, rows, [["Löschen", delete]])


func finish() -> bool:
	match tool:
		&"zones":
			return zones.finish()
		&"places":
			return places.finish()
	return false


func back() -> bool:
	return zones.back() if tool == &"zones" else places.back() if tool == &"places" else false


func delete() -> bool:
	match tool:
		&"zones":
			return zones.delete()
		&"places":
			return places.delete()
		&"start":
			return starts.delete()
	return false


func focus_name() -> void:
	({&"zones": zone_bar, &"places": place_bar, &"start": start_bar}[tool] as AreaBar).focus_name()


func _rename(text: String) -> void:
	match tool:
		&"zones":
			zones.set_field("name", text)
		&"places":
			places.set_field("name", text)
		&"start":
			starts.set_field("name", text)
