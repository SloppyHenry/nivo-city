extends SceneTree
## Send real input events for the terrain (drag brush, water, undo, generator,
## save, play). Needs a window:
##   godot --path . --script tools/dev/abnahme/b5_input_test.gd
## Output "B5 INPUT ok|FEHLER <Name>"; final line "B5 INPUT ERGEBNIS n/m". Untyped (--script).

var _bm: Node = null
var _t: Object = null
var _map: Object = null
var _cam: Object = null
var _ok := 0
var _total := 0
var _spot := Vector2.ZERO


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	TestKarte.setup(_bm, "b5")
	_t = _bm.get("terrain")
	_map = _bm.get("map")
	_cam = _bm.get("cam")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	# Neontal v2 brings its own terrain.
	_check(
		"Neontal mit Gelände und Gelände-Mesh", not _t.field.is_flat() and _t.view.tile_count > 0
	)
	_check("Karte mit gelaende", not _map.terrain.is_empty())
	_pick_spot()
	await _test_brush()
	await _test_follow()
	await _test_water()
	await _test_history()
	await _test_generator()
	await _test_save()
	await _test_overview()
	await _test_switch()
	TestKarte.cleanup()
	print("B5 INPUT ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("B5 INPUT %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	_mouse(e)


func _button(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	_mouse(e)


## [param shift]: sub-modes of a tool sit on Shift+digit (plain digits choose the tool).
func _key(code: Key, ctrl: bool = false, shift: bool = false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		e.shift_pressed = shift
		root.push_input(e)
	await _frames(2)


func _shot(name: String) -> void:
	await _frames(4)
	root.get_texture().get_image().save_png("res://.tmp/shots/b5_%s.png" % name)


func _screen(w: Vector2) -> Vector2:
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	return _cam.unproject_position(Vector3(w.x, 0.0, w.y)) / k


func _idle() -> void:
	var n := 0
	while (_t.is_busy() or _t.view.is_busy() or _bm.get("roads").editor.is_busy()) and n < 3600:
		await process_frame
		n += 1


func _tool(id: StringName) -> void:
	_bm.get("dock").emit_signal("tool_selected", id)
	await _frames(3)


func _pick_spot() -> void:
	for r: Object in _bm.get("roads").editor.plan.roads:
		var a: Vector3 = r.points[0]
		var b: Vector3 = r.points[r.points.size() - 1]
		if (
			Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) > 160.0
			and (a.z + b.z) * 0.5 > 550.0
			and _map.bounds.grow(-250.0).has_point(Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5))
		):
			_spot = Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
			return


## Drags with the key held from [a] to [b] in [n] steps; returns fps.
func _drag(a: Vector2, b: Vector2, n: int) -> float:
	_move(_screen(a))
	await _frames(2)
	_button(_screen(a), true)
	var t0 := Time.get_ticks_usec()
	for i: int in range(1, n + 1):
		_move(_screen(a.lerp(b, float(i) / n)))
		await process_frame
	var fps := float(n) / (float(Time.get_ticks_usec() - t0) / 1e6)
	_button(_screen(b), false)
	await _frames(2)
	return fps


func _test_brush() -> void:
	_cam.call("jump_to", _spot, 220.0)
	await _frames(8)
	await _tool(&"terrain")
	_check("Leiste sichtbar", _t.bar.visible and _t.active)
	await _key(KEY_1, false, true)
	_check("Taste 1 = Heben", int(_t.brush.mode) == 0)
	_t.brush.radius = 60.0
	_t.brush.strength = 2.5
	_move(_screen(_spot))
	await _frames(3)
	await _shot("pinsel_ring")
	var fps := await _drag(_spot + Vector2(-90, 60), _spot + Vector2(90, 60), 40)
	print("B5 MESSUNG pinsel_ziehen_fps=%.1f stempel_ms=%.1f" % [fps, _t.last_stamp_ms])
	_check("Pinsel ziehen >= 30 fps", fps >= 30.0, "%.1f" % fps)
	_check("Gelände gehoben", _t.field.height_at(_spot.x, _spot.y + 60.0) > 2.0)
	_check("Gelände-Mesh da", _t.view.tile_count > 0)
	await _shot("pinsel")
	print("B5 MESSUNG strichende_ms=%.1f" % _t.last_follow_ms)
	_check("Strichende < 150 ms", _t.last_follow_ms < 150.0, "%.1f" % _t.last_follow_ms)


func _test_follow() -> void:
	await _idle()
	var lifted := 0
	for r: Object in _bm.get("roads").editor.plan.roads:
		for p: Vector3 in r.points:
			if absf(p.x - _spot.x) < 80.0 and p.y > 1.0:
				lifted += 1
	_check("Straßen folgen dem Gelände", lifted > 0, str(lifted))
	var h: Object = _bm.get("houses")
	var up := 0
	for p: Object in h.cells.houses_near(_spot, 120.0):
		if p.transform.origin.y > 0.5:
			up += 1
	_check("Häuser folgen dem Gelände", up > 0, str(up))
	print("B5 Warnungen: %d" % _t.warnings.size())
	_cam.call("jump_to", _spot + Vector2(0, 40), 110.0)
	await _frames(10)
	await _shot("hang_boeschung")


func _test_water() -> void:
	_cam.call("jump_to", _spot + Vector2(300, 0), 260.0)
	await _frames(6)
	await _key(KEY_5, false, true)
	_check("Taste 5 = Wasser", int(_t.brush.mode) == 4)
	_t.brush.radius = 24.0
	# Center of the image: far from the minimap and the bar (cause of the earlier flickering).
	var a := _spot + Vector2(300, -100)
	await _drag(a, a + Vector2(0, 200), 30)
	_check("Fluss gemalt", _t.field.is_water_at(a.x, a.y + 100.0))
	await _idle()
	await _shot("fluss")


func _test_history() -> void:
	var a := _spot + Vector2(300, 0)
	_check("vor Rückgängig Wasser", _t.field.is_water_at(a.x, a.y))
	await _key(KEY_Z, true)
	await _idle()
	_check("Rückgängig: Fluss weg", not _t.field.is_water_at(a.x, a.y))
	await _key(KEY_Y, true)
	await _idle()
	_check("Wiederholen: Fluss da", _t.field.is_water_at(a.x, a.y))


func _test_generator() -> void:
	_cam.call("jump_to", Vector2(450.0, 300.0), 900.0)
	await _frames(10)
	var t0 := Time.get_ticks_usec()
	_t.bar.emit_signal("generate_pressed", {"seed": 11, "huegel": 0.8, "berge": 0.9, "taeler": 0.6})
	var seen := false
	while _t.gen.is_running():
		seen = seen or _t.bar._progress.visible
		await process_frame
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("B5 MESSUNG generator_ms=%.0f" % ms)
	_check("Generator < 3 s", ms < 3000.0, "%.0f" % ms)
	_check("Fortschritt sichtbar", seen)
	_check("Gelände erzeugt", not _t.field.is_flat())
	await _idle()
	await _shot("generator")


func _test_save() -> void:
	_t.bar.emit_signal("save_pressed")
	var back: Object = MapStore.load_map(TestKarte.dir())
	_check(
		"Speichern + Laden: Gelände",
		back != null and TerrainCodec.decode(back.terrain).heights == _t.field.heights
	)
	_check("Version 2", back != null and back.version == 2)


func _test_overview() -> void:
	await _tool(&"select")
	_cam.call("jump_to", Vector2(450.0, 300.0), 900.0)
	await _frames(40)
	var sv: SubViewport = _bm.get("_sv")
	var calls := BuildStats.draw_calls(sv)
	var prims := RenderingServer.viewport_get_render_info(
		sv.get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME
	)
	print("B5 MESSUNG uebersicht draw_calls=%d primitive=%d" % [calls, prims])
	_check("Übersicht < 2000 Draw Calls", calls < 2000)
	_check("Übersicht <= 6 M Primitive", prims <= 6000000)
	await _shot("uebersicht")


func _test_switch() -> void:
	_cam.call("jump_to", _spot, 90.0)
	await _frames(6)
	# Like a human: pause briefly; when idle (2 s) the lane network is prepared.
	await create_timer(2.6).timeout
	_bm.call("enter_play")
	await _frames(3)
	var ms: float = _bm.get("last_switch_ms")
	print("B5 MESSUNG bauen_zu_spielen_ms=%.0f" % ms)
	_check("Bauen -> Spielen < 0,5 s", ms < 500.0)
	_bm.call("enter_build")
	await _frames(3)
	_check("Spielen -> Bauen < 0,5 s", float(_bm.get("last_switch_ms")) < 500.0)
