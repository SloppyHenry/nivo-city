extends SceneTree
## Growth brush with real input: generate mountains and a river, choose "Grün & Deko", mode
## "Bewuchs" (Shift+5) and paint along the river, then "Fläche" (Shift+6) with two clicks, then
## F for the whole map; counts, timings, draw calls and fps of the overview; pictures into
## .tmp/shots/bewuchs_*. Window:
##   godot --path . --script tools/dev/abnahme/bewuchs_test.gd
## Output "BEWUCHS ok|FEHLER <Name>", final line "BEWUCHS ERGEBNIS n/m". Untyped (--script).

var _bm: Node = null
var _ok := 0
var _total := 0


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	if not GreenTool.GROWTH_READY:
		print("BEWUCHS ERGEBNIS übersprungen (GreenTool.GROWTH_READY aus)")
		quit(0)
		return
	for i: int in 150:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	TestKarte.setup(_bm, "bewuchs")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	var plants_before: int = _bm.get("map").greenery_objects.size()
	var base := await _overview("neontal")
	_check(
		"Neontal unverändert ohne Benutzeraktion",
		_bm.get("map").greenery_objects.size() == plants_before
	)
	var t: Object = _bm.get("terrain")
	t.bar.emit_signal("generate_pressed", {"seed": 11, "huegel": 0.8, "berge": 1.4, "taeler": 0.6})
	while t.gen.is_running():
		await process_frame
	await _idle()
	var path: Array = WasserPfad.downhill(t.field, 140)
	var w: Object = _bm.get("input_handler").water
	_tool(&"water")
	await _frames(3)
	w.set("points", PackedVector2Array(path))
	w.call("finish")
	await _idle()
	_tool(&"green")
	await _frames(4)
	var green: Object = _bm.get("houses").green
	await _key(KEY_5)
	_check("Taste 5 = Bewuchs", int(green.mode) == 4, str(green.mode))
	var mid: Vector2 = path[path.size() / 2]
	WasserPfad.look(_bm.get("cam"), t.field, mid, 140.0)
	await _frames(10)
	var n0: int = _bm.get("map").greenery_objects.size()
	await _drag(mid + Vector2(-40, -30), mid + Vector2(40, 30), 20)
	var n1: int = _bm.get("map").greenery_objects.size()
	print("BEWUCHS MESSUNG pinsel_neu=%d stempel_ms=%.1f" % [n1 - n0, green.last_ms])
	_check("Pinsel streut", n1 > n0, str(n1 - n0))
	_check("kein Baum im Fluss", _none_in_water(t.field, n0))
	await _shot("pinsel")
	await _key(KEY_6)
	await _click(mid + Vector2(60, -60))
	await _click(mid + Vector2(160, 40))
	await _idle()
	var n2: int = _bm.get("map").greenery_objects.size()
	print("BEWUCHS MESSUNG flaeche_neu=%d ms=%.0f" % [n2 - n1, green.last_ms])
	_check("Fläche füllen", n2 > n1, str(n2 - n1))
	await _key(KEY_F)
	await _idle()
	var n3: int = _bm.get("map").greenery_objects.size()
	print("BEWUCHS MESSUNG karte_neu=%d ms=%.0f gesamt=%d" % [n3 - n2, green.last_ms, n3])
	_check("ganze Karte füllen", n3 > n2, str(n3 - n2))
	await _key(KEY_Z, true)
	await _idle()
	_check("Rückgängig nimmt Karte zurück", _bm.get("map").greenery_objects.size() == n2)
	# Baseline again here: streets (bridge kit) have finished loading by now.
	base = await _overview("ohne_karte")
	await _key(KEY_Y, true)
	await _idle()
	var filled := await _overview("gefuellt")
	print(
		(
			"BEWUCHS MESSUNG fps_leer=%.1f fps_voll=%.1f draw_leer=%d draw_voll=%d"
			% [base[0], filled[0], base[1], filled[1]]
		)
	)
	_check(
		"Übersicht ohne merklichen Verlust (>= 90 %)",
		filled[0] >= base[0] * 0.9,
		"%.1f / %.1f" % [filled[0], base[0]]
	)
	WasserPfad.look(_bm.get("cam"), t.field, mid, 90.0)
	await _shot("nah")
	TestKarte.cleanup()
	print("BEWUCHS ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("BEWUCHS %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _tool(id: StringName) -> void:
	_bm.get("dock").call("set_tool", id)
	_bm.get("dock").emit_signal("tool_selected", id)


func _idle() -> void:
	var t: Object = _bm.get("terrain")
	var n := 0
	while (t.is_busy() or t.view.is_busy() or _bm.get("roads").editor.is_busy()) and n < 3600:
		await process_frame
		n += 1


func _key(code: Key, ctrl: bool = false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		e.shift_pressed = not ctrl and code >= KEY_1 and code <= KEY_9
		root.push_input(e)
	await _frames(3)


func _screen(w: Vector2) -> Vector2:
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	var y: float = _bm.get("terrain").field.height_at(w.x, w.y)
	return _bm.get("cam").unproject_position(Vector3(w.x, y, w.y)) / k


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _button(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	_mouse(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	_mouse(e)


func _click(w: Vector2) -> void:
	_move(_screen(w))
	await _frames(2)
	_button(_screen(w), true)
	await _frames(1)
	_button(_screen(w), false)
	await _frames(3)


func _drag(a: Vector2, b: Vector2, n: int) -> void:
	_move(_screen(a))
	await _frames(2)
	_button(_screen(a), true)
	for i: int in range(1, n + 1):
		_move(_screen(a.lerp(b, float(i) / n)))
		await process_frame
	_button(_screen(b), false)
	await _frames(3)


func _none_in_water(f: Object, from: int) -> bool:
	var list: Array = _bm.get("map").greenery_objects
	for i: int in range(from, list.size()):
		var o: Dictionary = list[i]
		var lv: float = f.water_height_at(float(o["x"]), float(o["z"]))
		if not is_nan(lv) and str(o["key"]).begins_with("baeume/"):
			return false
	return true


## fps and draw calls of the overview (900 m above the map center).
func _overview(name: String) -> Array:
	_bm.get("cam").call("jump_to", _bm.get("terrain").field.area().get_center(), 900.0)
	await _idle()
	await _frames(30)
	var t0 := Time.get_ticks_usec()
	await _frames(60)
	var fps := 60.0 / (float(Time.get_ticks_usec() - t0) / 1e6)
	var calls := BuildStats.draw_calls(_bm.get("_sv"))
	var by := {}
	for n: Node in root.find_children("*", "", true, false):
		var k := "%s<%s" % [n.get_class(), n.get_parent().name]
		by[k] = int(by.get(k, 0)) + 1
	var keys := by.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return by[a] > by[b])
	for k: String in keys.slice(0, 5):
		print("BEWUCHS DIAG knoten %s %d" % [k, by[k]])
	print(
		(
			"BEWUCHS DIAG %s process_ms=%.2f nodes=%d objects=%d"
			% [
				name,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			]
		)
	)
	await _shot("uebersicht_" + name)
	return [fps, calls]


func _shot(name: String) -> void:
	await _frames(6)
	root.get_texture().get_image().save_png("res://.tmp/shots/bewuchs_%s.png" % name)
