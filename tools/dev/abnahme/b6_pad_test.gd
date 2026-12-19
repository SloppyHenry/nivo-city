extends SceneTree
## Real gamepad input in build mode (--script, untyped like b6_ready_test).
##   godot --path . --script tools/dev/abnahme/b6_pad_test.gd
## Output "B6 PAD ok|FEHLER <Name>", final line "B6 PAD ERGEBNIS n/m".

const PadFrame := preload("res://tools/dev/abnahme/b6_pad_frame.gd")
const Spaet := preload("res://tools/dev/abnahme/spaet_klasse.gd")
var _bm: Node = null
var _b6: Object = null
var _pad: Object = null
var _panel: Node = null
var _map: Object = null
var _cam: Object = null
var _dock: Node = null
var _ok := 0
var _total := 0
var _spot := Vector2.ZERO
var _device := 0


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _frames(320)
	if current_scene == null:
		_check("Szene geladen", false)
		_finish()
		return
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node_or_null("BuildMode")
	_map = _bm.get("map")
	_cam = _bm.get("cam")
	_dock = _bm.get("dock")
	_b6 = _bm.get("b6")
	_panel = _b6.get("panel")
	_pad = _b6.get("pad")
	await _test_cursor()
	await _test_camera()
	await _test_tools()
	await _test_start()
	await PadFrame.run(self)
	await _test_ready()
	await _test_zoom()
	await _test_play_mode()
	await _shot()
	_finish()


func _finish() -> void:
	print("B6 PAD ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("B6 PAD %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _axis(axis: int, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = _device
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _hold_axis(axis: int, value: float, frames: int) -> void:
	_axis(axis, value)
	await _frames(frames)
	_axis(axis, 0.0)


func _status_text() -> String:
	var label: Label = _find_label(_dock, "Status")
	return label.text if label != null else ""


## Presses a pad button and returns the status line right after the press.
func _button(index: int) -> String:
	var down := InputEventJoypadButton.new()
	down.device = _device
	down.button_index = index
	down.pressed = true
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	await _frames(12)
	var status := _status_text()
	await _frames(10)
	var up := InputEventJoypadButton.new()
	up.device = _device
	up.button_index = index
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await _frames(20)
	return status


func _test_cursor() -> void:
	var before: Vector2 = _pad.get("cursor_position")
	await _hold_axis(JOY_AXIS_RIGHT_X, 1.0, 30)
	var after: Vector2 = _pad.get("cursor_position")
	_check(
		"Rechter Stick bewegt Cursor", after.x - before.x > 5.0, "%.1f px" % (after.x - before.x)
	)
	var cursor: Node = _pad.get("cursor")
	_check("PadCursor sichtbar", bool(cursor.get("visible")))


func _test_camera() -> void:
	var before: Vector2 = _cam.get("target")
	await _hold_axis(JOY_AXIS_LEFT_Y, 1.0, 30)
	var after: Vector2 = _cam.get("target")
	_check(
		"Linker Stick verschiebt Kamera",
		before.distance_to(after) > 1.0,
		"%.1f m" % before.distance_to(after)
	)


func _test_tools() -> void:
	_dock.call("set_tool", &"select")
	await _frames(5)
	var status := await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check("RB wählt nächstes Werkzeug", str(_dock.call("current_tool")) == "street")
	_check(
		"Werkzeugname in Statuszeile", "Werkzeug: Straßen" in str(_pad.get("status_text")), status
	)
	await _button(JOY_BUTTON_LEFT_SHOULDER)
	_check("LB wählt vorheriges Werkzeug", str(_dock.call("current_tool")) == "select")
	# Backwards over the end of the rail: Abreißen, Haltepunkte, Spielerstart.
	for i: int in 3:
		await _button(JOY_BUTTON_LEFT_SHOULDER)
	_check("LB läuft rückwärts bis Spielerstart", str(_dock.call("current_tool")) == "start")


func _status_has(part: String) -> bool:
	var label: Label = _find_label(_dock, "Status")
	return label != null and part in label.text


func _find_label(node: Node, name: String) -> Label:
	if node is Label and node.name == name:
		return node
	for c: Node in node.get_children():
		var found := _find_label(c, name)
		if found != null:
			return found
	return null


func _pick_spot() -> void:
	var roads_node: Object = _bm.get("roads")
	for r: Object in roads_node.editor.plan.roads:
		var a: Vector3 = r.points[0]
		var b: Vector3 = r.points[r.points.size() - 1]
		if Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) > 160.0:
			_spot = Vector2(
				(r.points[r.points.size() / 2] as Vector3).x,
				(r.points[r.points.size() / 2] as Vector3).z
			)
			return


func _aim() -> void:
	var k := Vector2(_bm.get("_sv").size) / root.get_visible_rect().size
	var p: Vector2 = _cam.unproject_position(Vector3(_spot.x, 0.0, _spot.y)) / k
	_pad.set("cursor_position", p)
	_pad.get("cursor").set("position", p)


func _test_start() -> void:
	_pick_spot()
	_cam.call("jump_to", _spot, 220.0)
	await _frames(30)
	await _frames(20)
	_map.set("player_start", {"x": 0.0, "z": 0.0, "rot": 0.0})
	_aim()
	var a_status := await _button(JOY_BUTTON_A)
	await _frames(10)
	var start: Dictionary = _map.get("player_start")
	_check("A setzt Spielerstart", bool(start.get("gesetzt", false)), str(start))
	_button(JOY_BUTTON_X)
	await _frames(10)
	_check(
		"X macht rückgängig",
		not bool((_map.get("player_start") as Dictionary).get("gesetzt", false))
	)
	_button(JOY_BUTTON_Y)
	await _frames(10)
	_check("Y wiederholt", bool((_map.get("player_start") as Dictionary).get("gesetzt", false)))


func _test_ready() -> void:
	_map.set("player_start", {"x": 15000.0, "z": 15000.0, "rot": 0.0})
	B6Island.add(_map)
	_panel.call("refresh")
	await _button(JOY_BUTTON_DPAD_UP)
	_check("D-Pad hoch öffnet Prüfpanel", bool(_panel.get("visible")))
	await _frames(10)
	_cam.call("jump_to", Vector2.ZERO, 500.0)
	await _frames(30)
	var before: Vector2 = _cam.get("target")
	var index := -1
	var issues: Array = _panel.get("issues")
	for i: int in issues.size():
		var e: Dictionary = issues[i]
		if (
			is_finite((e.get("where", Vector2.INF) as Vector2).x)
			and str(e.get("id", "")) != "kein_start"
		):
			index = i
			break
	var jump: Button = null
	if index >= 0:
		jump = (
			_panel.get_node_or_null("Inhalt/ScrollMaengel/ListeMaengel/EintragMangel_%d" % index)
			as Button
		)
	_check("Fund-Zeile vorhanden", jump != null)
	if jump != null:
		jump.grab_focus()
		_check("Fund-Zeile hat Fokus", root.gui_get_focus_owner() == jump)
		await _one_step(_panel as Control)
		jump.grab_focus()
		var status := await _button(JOY_BUTTON_A)
		await _frames(30)
		_check("A fährt zum Fund", before.distance_to(_cam.get("target")) > 0.5, status)
	await _button(JOY_BUTTON_B)
	_check("B schließt Prüfpanel", not bool(_panel.get("visible")))
	B6Island.remove(_map)


func _test_zoom() -> void:
	var before := float(_cam.get("height"))
	await _hold_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0, 20)
	_check("RT hebt Kamera", float(_cam.get("height")) > before + 1.0)
	before = float(_cam.get("height"))
	await _hold_axis(JOY_AXIS_TRIGGER_LEFT, 1.0, 20)
	_check("LT senkt Kamera", float(_cam.get("height")) < before - 1.0)


func _test_play_mode() -> void:
	_bm.call("enter_play")
	await _frames(20)
	var before := float(_cam.get("height"))
	await _hold_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0, 20)
	_check("Pad im Spielen ohne Wirkung", is_equal_approx(float(_cam.get("height")), before))
	_bm.call("enter_build", true)
	await _frames(20)


func _shot() -> void:
	_cam.call("jump_to", _spot, 220.0)
	_map.set("player_start", {"x": 0.0, "z": 0.0, "rot": 0.0})
	_aim()
	_button(JOY_BUTTON_A)
	await _frames(15)
	_pad.get("cursor").set("visible", true)
	_pad.get("cursor").queue_redraw()
	await _frames(10)
	var tex := root.get_texture()
	var img: Image = null
	if tex != null:
		img = tex.get_image()
	if img == null:
		print("B6 PAD hinweis: headless ohne Bild, kein Screenshot")
		return
	img.save_png("res://.tmp/shots/b6_gamepad.png")


## D-pad right in a dialog moves the focus by exactly one element (BuildPad, not ui_right too).
func _one_step(root: Control) -> void:
	var list: Array = Spaet.of("PadMath").focus_list(root)
	var at := list.find(root.get_viewport().gui_get_focus_owner())
	await _button(JOY_BUTTON_DPAD_RIGHT)
	var now := list.find(root.get_viewport().gui_get_focus_owner())
	_check(
		"D-Pad rechts im Dialog = ein Schritt", now == (at + 1) % list.size(), "%d→%d" % [at, now]
	)
