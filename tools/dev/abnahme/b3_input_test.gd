extends SceneTree
## Send real input events for the street tools (straight, Esc/right click, curve,
## demolition, type change, Ctrl+Z/Y, save + reload, frames). Needs a window:
##   godot --path . --script tools/dev/abnahme/b3_input_test.gd
## Output "B3 INPUT ok|FEHLER <Name>"; final line "B3 INPUT ERGEBNIS n/m". Untyped (--script).

var _bm: Node = null
var _roads: Object = null
var _map: Object = null
var _ok := 0
var _total := 0


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	_roads = _bm.get("roads")
	_map = _bm.get("map")
	TestKarte.setup(_bm, "b3")
	while not _roads.store.is_ready():
		await process_frame
	_bm.get("cam").call("jump_to", Vector2(0.0, 0.0), 120.0)
	await _frames(4)
	_bm.get("dock").emit_signal("tool_selected", &"street")
	await _frames(2)
	await _test_line()
	await _test_cancel()
	await _test_curve()
	await _test_history()
	await _test_save()
	await _test_bridge()
	await _test_perf()
	TestKarte.cleanup()
	print("B3 INPUT ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


## Root window position (virtual pixels) of a ground point.
func _screen(cam: Camera3D, w: Vector2) -> Vector2:
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	return cam.unproject_position(Vector3(w.x, 0.0, w.y)) / k


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("B3 INPUT %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	_mouse(e)


func _click(p: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_move(p)
	await _frames(2)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.position = p
		_mouse(e)
	await _frames(2)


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
	await _frames(3)
	root.get_texture().get_image().save_png("res://.tmp/shots/b3_%s.png" % name)


func _segs() -> int:
	return _map.segments.size()


func _wait_idle() -> void:
	var n := 0
	while _roads.editor.is_busy() and n < 600:
		await process_frame
		n += 1


func _test_line() -> void:
	var s0 := _segs()
	await _key(KEY_1, false, true)
	await _click(Vector2(250, 180))
	_move(Vector2(400, 180))
	await _frames(3)
	_check("Vorschau gültig", _roads.tool.current.has("valid"))
	await _shot("vorschau")
	await _click(Vector2(400, 180))
	await _wait_idle()
	_check("Gerade erzeugt Segmente", _segs() > s0, "%d -> %d" % [s0, _segs()])
	await _shot("gerade")


func _test_cancel() -> void:
	await _click(Vector2(300, 100))
	_check("Zeichnen aktiv", _roads.tool.is_drawing())
	await _click(Vector2(300, 100), MOUSE_BUTTON_RIGHT)
	_check("Rechtsklick bricht ab", not _roads.tool.is_drawing())
	await _click(Vector2(300, 100))
	await _key(KEY_ESCAPE)
	_check("Esc bricht ab", not _roads.tool.is_drawing())


func _test_curve() -> void:
	var s0 := _segs()
	await _key(KEY_2, false, true)
	await _click(Vector2(200, 250))
	await _click(Vector2(300, 220))
	_move(Vector2(400, 280))
	await _frames(3)
	await _shot("kurve")
	await _click(Vector2(400, 280))
	await _wait_idle()
	_check("Kurve erzeugt Segmente", _segs() > s0, "%d -> %d" % [s0, _segs()])


func _test_history() -> void:
	var s1 := _segs()
	await _key(KEY_Z, true)
	await _wait_idle()
	_check("Strg+Z nimmt zurück", _segs() < s1, "%d -> %d" % [s1, _segs()])
	await _key(KEY_Y, true)
	await _wait_idle()
	_check("Strg+Y stellt her", _segs() == s1)


func _test_save() -> void:
	_roads.save()
	var dir: String = TestKarte.dir()
	var back: Object = MapStore.load_map(dir)
	_check("Speichern + Laden", back != null and back.segments.size() == _segs())
	_check("Knoten gleich", back != null and back.nodes.size() == _map.nodes.size())


## Preview while dragging: fps and computing time; lane network rebuild while playing.
func _test_perf() -> void:
	await _key(KEY_1, false, true)
	await _click(Vector2(250, 300))
	var t0 := Time.get_ticks_msec()
	var n := 0
	var worst := 0.0
	for i: int in 90:
		_move(Vector2(260 + i * 4, 300 - i))
		await process_frame
		n += 1
		worst = maxf(worst, _roads.tool.last_preview_ms)
	var fps := float(n) / (float(Time.get_ticks_msec() - t0) / 1000.0)
	print("B3 MESSUNG vorschau fps=%.1f worst_preview_ms=%.1f" % [fps, worst])
	# Tool share: the preview must fit into a 30 fps frame (33 ms). The frame rate itself
	# has depended on rendering the dense center and on machine load since Neontal v2 (terrain, 720p).
	_check("Vorschau-Rechenzeit < 33 ms", worst < 33.0, "%.1f ms" % worst)
	_check("Vorschau >= 20 fps", fps >= 20.0, "%.1f" % fps)
	await _key(KEY_ESCAPE)
	await _wait_idle()
	await _frames(240)
	_bm.call("enter_play")
	await _frames(3)
	print(
		(
			"B3 MESSUNG spurnetz_ms=%.0f umschalten_ms=%.0f"
			% [_roads.lanes_ms, _bm.get("last_switch_ms")]
		)
	)
	_check("Spurnetz neu gebaut", _roads.lanes_ms > 0.0)


## Street across the canal: a bridge is created.
func _test_bridge() -> void:
	_bm.get("cam").call("jump_to", Vector2(0.0, -446.0), 200.0)
	await _frames(6)
	var s0 := _segs()
	await _key(KEY_1, false, true)
	var cam: Camera3D = _bm.get("cam")
	var p_a := _screen(cam, Vector2(0.0, -446.0 - 100.0))
	var p_b := _screen(cam, Vector2(0.0, -446.0 + 100.0))
	await _click(p_a)
	_move(p_b)
	await _frames(3)
	var bridge: bool = _roads.tool.current.get("info", {}).get("bridge", false)
	_check("Brücke erkannt", bridge)
	await _shot("bruecke_vorschau")
	await _click(p_b)
	await _key(KEY_ESCAPE)
	await _wait_idle()
	_check("Brücke gebaut", _segs() > s0)
	await _shot("bruecke")
	_bm.get("cam").call("jump_to", Vector2(0.0, 0.0), 120.0)
	await _frames(4)
