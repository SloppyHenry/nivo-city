extends Node
## Screenshots of the HUD (lamp, mission, battery, night clock) and the pause menu in three
## window sizes, into `out_dir` (override with `-- out=<dir>`). Also walks to the last pause entry
## with keyboard, controller and mouse wheel and checks that it is visible.

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1280, 480)]

var out_dir := "res://.tmp/shots/hud-pause"
var _layer := CanvasLayer.new()


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out_dir = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out_dir)
	add_child(_layer)
	var back := ColorRect.new()
	back.color = NeonPalette.NIGHT_SKY.lerp(NeonPalette.FOG, 0.3)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(back)
	var failed := false
	for size: Vector2i in SIZES:
		# A desktop panel would shorten a window as big as the screen.
		if size == DisplayServer.screen_get_size():
			get_window().mode = Window.MODE_FULLSCREEN
		else:
			get_window().mode = Window.MODE_WINDOWED
			get_window().size = size
		await _frames(20)
		print("wanted %s, window %s" % [size, get_window().size])
		var tag := "%dx%d" % [size.x, size.y]
		var view := _hud(false)
		await _snap("hud_angebote_%s.png" % tag)
		view.queue_free()
		view = _hud(true)
		await _snap("hud_mission_auto_%s.png" % tag)
		# The controller cross in place of the buttons, with the battery above it.
		await _frames(2)
		view._dock.visible = true
		view._dock.show_lamp(true)
		(view._body.get_node(NodePath(HudView.MENU_BUTTONS)) as Control).visible = false
		await _snap("hud_gamepad_%s.png" % tag)
		view.queue_free()
		failed = (await _pause(tag)) or failed
	print("RESULT: %s" % ("FAIL" if failed else "ok"))
	get_tree().quit(1 if failed else 0)


func _state(driving: bool) -> ClientState:
	var state := ClientState.new()
	state.welcomed = true
	state.name = "Kira"
	state.cash = 4250
	state.clock_seconds = 19.0
	state.life = {
		"ruf": {"ansehen": 100.0, "strassenruf": 100.0},
		"inventar": [{"id": "x", "anzahl": 2}],
		"fahrzeuge": [{"typ": "eauto", "akku": 80, "reichweite_m": 12300}],
	}
	if driving:
		state.life["npc_auftrag"] = {"id": "a", "titel": "Paket zum Hafen"}
		state.navi = {"punkte": [], "ziel": {"name": "Hafen"}, "meter": 1200, "sekunden": 180}
	else:
		state.life["npc_angebot"] = [{"id": "a"}, {"id": "b"}]
	return state


func _hud(driving: bool) -> HudView:
	var view := HudView.new()
	_layer.add_child(view)
	view.own_car = func() -> bool: return true
	view.show_pose(Vector2(124.5, 78.2), 0.0, 2 if driving else 1)
	view.show_state(_state(driving))
	return view


## Pause menu with all entries, then with extra ones so the list has to scroll.
func _pause(tag: String) -> bool:
	var failed := false
	for extra: int in [0, 14]:
		var menu := PauseMenu.new()
		menu.session = GameSession.new()
		menu.session.client = GameClient.new()
		_layer.add_child(menu)
		for i: int in extra:
			menu.add_button("Zusatz %d" % (i + 1), func() -> void: pass)
		await _frames(10)
		var part := "pause_scroll" if extra > 0 else "pause"
		await _snap("%s_%s.png" % [part, tag])
		for way: String in ["key", "pad", "wheel"]:
			var ok: bool = await _reach_last(menu, way)
			print("%s %s %s: last entry reached=%s" % [tag, part, way, ok])
			failed = failed or not ok
			if way == "key":
				await _snap("%s_unten_%s.png" % [part, tag])
		var fits := get_viewport().get_visible_rect().encloses(menu.panel.get_global_rect())
		print("%s %s: panel inside window=%s" % [tag, part, fits])
		failed = failed or not fits
		menu.session.client.free()
		menu.session.free()
		menu.free()
	return failed


## Walks to the last entry with real input events; true if it is fully visible (and, with
## the keyboard or controller, focused; with the mouse, clickable).
func _reach_last(menu: PauseMenu, way: String) -> bool:
	menu.focus_first()
	await _frames(3)
	var last := menu.list.get_child(-1) as Button
	for _i: int in menu.list.get_child_count() - 1:
		_push(way, menu.panel.get_global_rect().get_center())
		await _frames(2)
	await _frames(5)
	var scroll := menu.list.get_parent() as ScrollContainer
	if not scroll.get_global_rect().grow(1.0).encloses(last.get_global_rect()):
		return false
	if way != "wheel":
		return last.has_focus()
	# A lambda on the last entry would quit the game: look at the hovered control instead.
	var motion := InputEventMouseMotion.new()
	motion.position = last.get_global_rect().get_center()
	get_viewport().push_input(motion, true)
	await _frames(2)
	return get_viewport().gui_get_hovered_control() == last


func _push(way: String, at: Vector2) -> void:
	for down: bool in [true, false]:
		var event: InputEvent
		if way == "key":
			var key := InputEventKey.new()
			key.keycode = KEY_DOWN
			key.physical_keycode = KEY_DOWN
			key.pressed = down
			event = key
		elif way == "pad":
			var pad := InputEventJoypadButton.new()
			pad.button_index = JOY_BUTTON_DPAD_DOWN
			pad.pressed = down
			event = pad
		else:
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
			wheel.position = at
			wheel.pressed = down
			event = wheel
		get_viewport().push_input(event, true)


func _frames(n: int) -> void:
	for _i: int in n:
		await get_tree().process_frame


func _snap(file_name: String) -> void:
	await _frames(20)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(file_name))
	print("Saved: %s" % out_dir.path_join(file_name))
