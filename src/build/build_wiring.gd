class_name BuildWiring
extends RefCounted
## Helpers of [BuildMode] that keep its file short: the input wiring, the editor preview's
## ground pick and the shortcuts that must win over a focused number field.

const PREVIEW_HINT := "VORSCHAU · Klick: Figur absetzen · Esc: zurück zum Vogel · B: zurück zum Editor"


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
	h.close_props = m.dock.props.close
	h.toggle_debug = m.dock.toggle_debug
	h.toggle_minimap = m.dock.toggle_minimap
	h.daylight = m.daylight.toggle
	h.preview = m.enter_preview
	h.preview_click = m.preview_click
	h.in_preview = func() -> bool: return m.preview
	h.bird_view = func() -> bool: return modes.mode == PlayerModeSwitch.Mode.VOGEL
	h.overlay_on = m.visuals.overlay.visible
	h.underground = m.roads.bar.kind_row.toggle_underground
	m.roads.bar.kind_row.underground_toggled.connect(m.terrain.view.set_underground)
	h.pick = func(e: InputEvent) -> bool:
		return BuildPick.try(e, m.dock, m.pointer, m.houses, m.roads)


## Connects the menu and catalog signals of [member BuildMode.dock].
static func dock(m: BuildMode) -> void:
	m.dock.save_pressed.connect(m.roads.save)
	m.dock.save_as_pressed.connect(m.maps.ask_save_as)
	m.dock.new_map_pressed.connect(m.maps.open_new)
	m.dock.versions_pressed.connect(m.maps.open_versions)
	# Before BuildTerrain.setup connects the generator: the backup comes first.
	m.terrain.bar.generate_pressed.connect(m.maps.backup_before_terrain)
	m.dock.preview_pressed.connect(m.enter_preview)
	m.dock.daylight_toggled.connect(m.daylight.toggle)
	m.dock.map_action.connect(func(key: String) -> void: map_action(m, key))
	m.dock.catalog_item_chosen.connect(
		func(tool_id: StringName, key: String) -> void: catalog_item(m, tool_id, key)
	)


## Pointer position, terrain height and the F3 numbers into the status line of [param m].
static func status(m: BuildMode, sv: SubViewport) -> void:
	var spot: Variant = m.pointer.last_hit
	var h := 0.0
	if spot != null and m.terrain.field != null:
		var p: Vector2 = spot
		h = m.terrain.field.height_at(p.x, p.y)
	m.dock.set_pointer(spot, h)
	m.dock.set_debug(BuildStats.text(m.cam.height, BuildStats.draw_calls(sv), m.visuals.stage.far))


## Applies a selection from the build catalog or quick strip to the active tool.
static func catalog_item(m: BuildMode, tool_id: StringName, key: String) -> void:
	match tool_id:
		&"street":
			m.roads.bar.select_class(key)
		&"house":
			m.houses.house.key = key
		&"district":
			m.houses.house.quarter = key
		&"green":
			m.houses.green.species = [key]
			m.houses.green.mode = GreenTool.Mode.SINGLE
		&"terrain":
			m.terrain.bar.select_mode(int(key))
		&"stop":
			m.b6.stop_tool.kind = key


## Ground point (xz) under [param screen] seen by [param cam]: the first collider, otherwise
## the plane y = 0 (flat ground without a body). [constant Vector2.INF] if there is none.
static func ground_hit(cam: Camera3D, screen: Vector2) -> Vector2:
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 5000.0)
	var res := cam.get_world_3d().direct_space_state.intersect_ray(q)
	if not res.is_empty():
		var p: Vector3 = res["position"]
		return Vector2(p.x, p.z)
	var t := -from.y / dir.y if absf(dir.y) >= 0.0001 else -1.0
	if t < 0.0:
		return Vector2.INF
	var g := from + dir * t
	return Vector2(g.x, g.z)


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
	BuildPlayer.here_return = {}
	m.cam.jump_to(back["spot"] as Vector2, float(back["height"]))


## "Karte" menu entries that need more than the map management: "Hier starten", "Veröffentlichen".
static func map_action(m: BuildMode, key: String) -> void:
	if key == "settings":
		m.input_handler.edge.attach(m.maps.settings)
	elif key == "here":
		play_here(m)
	elif key == "publish":
		m.roads.save()
		m.maps.publish.show_findings = m.b6.request_check
		if not m.maps.open_publish(m.b6.check_now()):
			m.dock.set_status("Zum Veröffentlichen die Karte erst unter einem Namen speichern.")
