class_name BuildWiring
extends RefCounted
## Helpers of [BuildMode] that keep its file short: the input wiring, the editor preview's
## ground pick and the shortcuts that must win over a focused number field.


## Connects [member BuildMode.input_handler] with the tools and actions of [param m].
static func input(m: BuildMode, modes: PlayerModeSwitch) -> void:
	var h := m.input_handler
	h.maps = m.maps
	h.b6 = m.b6
	h.pointer = m.pointer
	h.roads = m.roads
	h.houses = m.houses
	h.terrain = m.terrain
	h.water.setup(m)
	h.metro.setup(m)
	h.demolish.setup(m)
	_hints(m)
	h.edge.setup(m, m.get_parent().get_node("DriveController") as DriveController, modes)
	h.views.setup(m)
	m.houses.green.field = m.terrain.field
	m.b6.set_terrain(func() -> HeightField: return m.terrain.field)
	h.cam = m.cam
	h.play = m.b6.request_play
	h.play_here = play_here.bind(m)
	m.mode_changed.connect(func(mode: BuildSwitch.Mode) -> void: _back_from_here(m, mode))
	h.to_build = m.enter_build
	h.check = m.b6.request_check
	h.undo = m.undo
	h.redo = m.redo
	h.plan = m.toggle_plan
	h.overlay = m.visuals.set_visible
	h.save = m.roads.save
	h.choose_tool = m.dock.choose_index
	h.close_props = m.dock.close_side
	h.leave_tool = func() -> bool:
		return m.dock.current_tool() != &"select" and m.dock.take_tool(&"select")
	h.toggle_debug = m.dock.hints.toggle_debug
	h.toggle_minimap = m.dock.toggle_minimap
	h.daylight = toggle_light.bind(m)
	h.preview = m.enter_preview
	h.in_preview = func() -> bool: return m.preview
	h.preview_view = BuildPreview.toggle.bind(m)
	m.history.changed.connect(BuildPreview.note_edit.bind(m))
	h.overlay_on = m.visuals.overlay.visible
	h.underground = m.roads.bar.kind_row.toggle_underground
	m.roads.bar.kind_row.underground_toggled.connect(m.terrain.view.set_underground)
	h.pick = func(e: InputEvent) -> bool:
		return BuildPick.try(e, m.dock, m.pointer, m.houses, m.roads)


## Nothing half done is left when the game begins: the last brush stroke, shops and homes.
static func settle(m: BuildMode) -> void:
	m.terrain.flush()
	if m.history.can_undo():
		m.houses.resettle.finish()


## The status line names the keys of the active tool's mode ([BuildHelp]).
static func _hints(m: BuildMode) -> void:
	var h := m.input_handler
	m.dock.hints.mode_source = func(id: StringName) -> int:
		match id:
			&"street":
				return m.roads.tool.mode
			&"house", &"green":
				return m.houses.bar.mode_of(id)
			&"terrain":
				return m.terrain.brush.mode
			&"water":
				return h.water.mode
			&"metro":
				return h.metro.mode
			&"zones":
				return m.b6.areas.zones.mode
			&"places":
				return int(MapPlaces.is_area(m.b6.areas.places.kind))
			&"demolish":
				return h.demolish.modes.mode
		return 0
	m.roads.bar.resized_content.connect(m.dock.context.refit)
	var again := m.dock.hints.refresh.unbind(1)
	m.roads.bar.mode_selected.connect(again)
	m.houses.bar.config_changed.connect(again)
	m.terrain.bar.brush_changed.connect(m.dock.hints.refresh.unbind(4))
	h.water.bar.changed.connect(m.dock.hints.refresh.unbind(2))
	m.b6.areas.refreshed.connect(m.dock.hints.refresh)


## Connects the menu and catalog signals of [member BuildMode.dock].
static func dock(m: BuildMode) -> void:
	m.dock.save_pressed.connect(m.roads.save)
	m.dock.save_as_pressed.connect(m.maps.ask_save_as)
	m.dock.new_map_pressed.connect(m.maps.open_new)
	m.dock.versions_pressed.connect(m.maps.open_versions)
	# Before BuildTerrain.setup connects the generator: the backup comes first.
	m.terrain.bar.generate_pressed.connect(m.maps.backup_before_terrain)
	m.dock.preview_pressed.connect(m.enter_preview)
	m.dock.daylight_toggled.connect(toggle_light.bind(m))
	m.dock.map_action.connect(func(key: String) -> void: map_action(m, key))
	_green_cards(m)
	BuildShops.setup(m.dock, m.houses)
	m.dock.catalog_item_chosen.connect(
		func(tool_id: StringName, key: String) -> void: catalog_item(m, tool_id, key)
	)


## Cards of the green tool follow its mode: "Bewuchs" and "Fläche" only know mixes, a single
## click only places models. Below the cards stand the versions of the chosen tree
## ([TreeStyleRow]). The chosen card is marked whenever a tool comes back.
static func _green_cards(m: BuildMode) -> void:
	var bar := m.houses.bar
	var styles := TreeStyleRow.new()
	m.dock.context.add_bar(styles)
	styles.style_chosen.connect(bar.select_green)
	m.dock.context.item_source = func(id: StringName) -> Array:
		if id != &"green":
			return BuildDockItems.items_for(id)
		var mode := bar.mode_of(id) as GreenTool.Mode
		var rules := mode == GreenTool.Mode.GROWTH or mode == GreenTool.Mode.AREA
		return BuildDockItems.green_items(mode != GreenTool.Mode.SINGLE, not rules, styles.chosen)
	var last: Array[int] = [-1]
	bar.config_changed.connect(
		func(_cfg: Dictionary) -> void:
			var green := m.dock.current_tool() == &"green"
			var fresh := styles.show_for(bar.green_key() if green else "")
			if green and (fresh or bar.mode_of(&"green") != last[0]):
				last[0] = bar.mode_of(&"green")
				m.dock.context.refresh()
				m.dock.context.mark(bar.green_key())
	)
	m.dock.tool_selected.connect(
		func(id: StringName) -> void:
			styles.show_for(bar.green_key() if id == &"green" else "")
			match id:
				&"house":
					m.dock.context.mark(m.houses.house.key)
				&"district":
					m.dock.context.mark(m.houses.house.quarter)
				&"green":
					m.dock.context.mark(bar.green_key())
	)


## "Arbeitslicht / Spiellicht" (menu "Karte", key T).
static func toggle_light(m: BuildMode) -> void:
	m.dock.set_status(m.daylight.toggle())


## Pointer position, terrain height and the F3 numbers into the status line of [param m].
static func status(m: BuildMode, sv: SubViewport) -> void:
	var spot: Variant = m.pointer.last_hit
	var h := 0.0
	if spot != null and m.terrain.field != null:
		var p: Vector2 = spot
		h = m.terrain.field.height_at(p.x, p.y)
	m.dock.hints.set_pointer(spot, h)
	var calls := BuildStats.draw_calls(sv)
	m.dock.hints.set_debug(BuildStats.text(m.cam.height, calls, m.visuals.stage.far))


## Applies a selection from the build catalog or quick strip to the active tool.
static func catalog_item(m: BuildMode, tool_id: StringName, key: String) -> void:
	match tool_id:
		&"street":
			m.roads.bar.select_class(key)
		&"house":
			m.houses.bar.select_key(key)
			m.houses.house.key = key
		&"district":
			m.houses.house.quarter = key
		&"green":
			m.houses.bar.select_green(key)
		&"terrain":
			m.terrain.bar.select_mode(int(key))
		&"stop":
			m.b6.stop_tool.kind = key


## Input that must come before the GUI: the gamepad inside the context bar ([BuildDockPad])
## and the shortcuts of [method early_shortcut]. True if used up.
static func early(m: BuildMode, event: InputEvent) -> bool:
	if BuildDockPad.eats_release(m.dock, event):
		m.input_handler.handle(event, m.mode)  # BuildPad still learns the button is up
		return true
	if BuildDockPad.capture(m.dock, event):
		return true
	if m.b6.pad != null and m.b6.pad.owns(event):
		m.b6.pad.handle(event, m.mode)  # a dialog: one move or press per pad event
		return true
	return early_shortcut(event, m.get_viewport()) and m.input_handler.handle(event, m.mode)


## Ctrl/Cmd+Z, +Y, +S before the GUI: a focused number field (radius, strength) would
## otherwise swallow them. Free text fields (map name) keep their own undo. True if one of
## them should go to the build input now.
static func early_shortcut(event: InputEvent, viewport: Viewport) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	if (
		not (key.ctrl_pressed or key.meta_pressed)
		or key.physical_keycode not in [KEY_Z, KEY_Y, KEY_S]
	):
		return false
	var focus := viewport.gui_get_focus_owner()
	if focus is TextEdit or (focus is LineEdit and not (focus.get_parent() is SpinBox)):
		return false
	if focus != null:
		focus.release_focus()
	return true


## "Hier starten": test run at the point under the editor camera ([ProbeStart]).
static func play_here(m: BuildMode) -> void:
	if m.mode == BuildSwitch.Mode.SPIELEN or m.maps.blocking():
		return
	BuildPlayer.request_here(m.terrain.field)
	BuildPlayer.here_return = {"spot": m.cam.target, "height": m.cam.height}
	if not m.b6.request_play():
		BuildPlayer.here_pending = false
		BuildPlayer.here_return = {}


## Back in the editor after "Hier starten": the camera returns to where the test run began.
static func _back_from_here(m: BuildMode, mode: BuildSwitch.Mode) -> void:
	var back := BuildPlayer.here_return
	if mode != BuildSwitch.Mode.BAUEN or back.is_empty():
		return
	BuildPreview.clear(m)
	BuildPlayer.here_return = {}
	m.cam.jump_to(back["spot"] as Vector2, float(back["height"]))


## "Karte" menu entries that need more than the map management: "Hier starten", "Veröffentlichen".
static func map_action(m: BuildMode, key: String) -> void:
	if key == "settings":
		m.input_handler.edge.attach(m.maps.settings)
	elif key == "here":
		play_here(m)
	elif key == "live":
		m.maps.open_live()
	elif key == "weather":
		m.dock.set_status(BuildCalm.toggle_weather(m))
	elif key == "publish":
		m.roads.save()
		m.maps.publish.show_findings = m.b6.request_check
		if not m.maps.open_publish(m.b6.check_now()):
			m.dock.set_status("Zum Veröffentlichen die Karte erst unter einem Namen speichern.")
