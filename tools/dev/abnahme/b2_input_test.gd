extends SceneTree
## B2: echte Eingabe-Ereignisse in den Bau-Modus schicken und Kamera/Zustand prüfen:
## WASD, Rechtsziehen, Mausrad, Q/E, Tab-Plan, Klick im Plan (Kamera fährt hin), Strg+Z/Y,
## Taste B (Bauen ↔ Spielen, Zeit). Braucht ein Fenster (nicht headless):
##   godot --path . --script tools/dev/abnahme/b2_input_test.gd
## Ausgabe "B2 INPUT ok|FEHLER <Name>"; Endzeile "B2 INPUT ERGEBNIS n/m"; Exit-Code 1 bei Fehler.
## Untypisiert: mit --script sind die Autoloads beim Übersetzen noch nicht da.

var _bm: Node = null
var _cam: Node3D = null
var _ok := 0
var _total := 0


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	_cam = _bm.get("cam")
	_cam.call("jump_to", Vector2(450.0, 400.0), 300.0)
	await _frames(3)
	await _test_wasd()
	await _test_mouse()
	await _test_keys_rotate()
	await _test_plan()
	await _test_history()
	await _test_switch()
	print("B2 INPUT ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


## Taste/Zeit halten: Bilder abwarten, bis [sec] Sekunden vergangen sind (robust bei Laderuckeln).
func _hold(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) < sec * 1000.0:
		await process_frame
	await process_frame


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("B2 INPUT %s %s %s" % ["ok" if cond else "FEHLER", name, info])


## Mausereignis wie vom Betriebssystem: in Fensterpixeln (Inhalt ist skaliert), über Input.
func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	var mm := e as InputEventMouseMotion
	if mm != null:
		mm.relative *= k
	Input.parse_input_event(e)


func _tgt() -> Vector2:
	return _cam.get("target")


func _key(
	code: Key, pressed: bool = true, ctrl: bool = false, shift: bool = false
) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	e.ctrl_pressed = ctrl
	e.shift_pressed = shift
	return e


func _tap(code: Key, ctrl: bool = false, shift: bool = false) -> void:
	root.push_input(_key(code, true, ctrl, shift))
	root.push_input(_key(code, false, ctrl, shift))


func _test_wasd() -> void:
	var p0 := _tgt()
	Input.parse_input_event(_key(KEY_W))
	await _hold(0.5)
	Input.parse_input_event(_key(KEY_W, false))
	var p1 := _tgt()
	_check("W schiebt nach Norden", p1.y < p0.y - 5.0, "%s -> %s" % [p0, p1])
	Input.parse_input_event(_key(KEY_D))
	await _hold(0.5)
	Input.parse_input_event(_key(KEY_D, false))
	_check("D schiebt nach Osten", _tgt().x > p1.x + 5.0)


func _wheel(up: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	e.pressed = true
	e.position = Vector2(320.0, 180.0)
	_mouse(e)


func _test_mouse() -> void:
	var h0: float = _cam.get("height")
	_wheel(true)
	await _frames(2)
	var h1: float = _cam.get("height")
	_check("Mausrad hoch zoomt hinein", h1 < h0, "%.0f -> %.0f" % [h0, h1])
	_wheel(false)
	_wheel(false)
	await _frames(2)
	_check("Mausrad runter zoomt heraus", float(_cam.get("height")) > h1)
	for i: int in 60:
		_wheel(false)
	await _frames(2)
	_check("Höhe höchstens 900 m", float(_cam.get("height")) <= 900.01)
	for i: int in 80:
		_wheel(true)
	await _frames(2)
	_check("Höhe mindestens 25 m", float(_cam.get("height")) >= 24.99)
	_cam.call("jump_to", _tgt(), 300.0)
	var p0 := _tgt()
	var m := InputEventMouseMotion.new()
	m.position = Vector2(300.0, 200.0)
	m.relative = Vector2(80.0, 0.0)
	m.button_mask = MOUSE_BUTTON_MASK_RIGHT
	_mouse(m)
	await _frames(2)
	_check("Rechtsziehen verschiebt", _tgt().x < p0.x - 10.0, "%s -> %s" % [p0, _tgt()])


func _test_keys_rotate() -> void:
	var y0: float = _cam.get("yaw")
	_tap(KEY_E)
	await _frames(2)
	_check("E dreht +45°", is_equal_approx(float(_cam.get("yaw")), y0 + 45.0))
	_tap(KEY_Q)
	await _frames(2)
	_check("Q dreht zurück", is_equal_approx(float(_cam.get("yaw")), y0))


func _test_plan() -> void:
	var big: Control = _bm.get("plans").get("big")
	var mini: Control = _bm.get("plans").get("mini")
	_tap(KEY_TAB)
	await _frames(2)
	_check("Tab öffnet den großen Plan", big.visible and not mini.visible)
	var world := Vector2(-200.0, 300.0)
	var px: Vector2 = big.call("to_screen", world) + big.global_position
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = px
	_mouse(e)
	await _frames(90)
	var d := _tgt().distance_to(world)
	_check("Klick im Plan fährt die Kamera hin", d < 2.0, "Abstand %.1f m" % d)
	_tap(KEY_TAB)
	await _frames(2)
	_check("Tab schließt den Plan", not big.visible and mini.visible)


func _test_history() -> void:
	var map: Object = _bm.get("map")
	var hist: Object = _bm.get("history")
	var cap: Script = load("res://src/build/map_state.gd")
	var before: Dictionary = cap.call("capture", map)
	var props: Array = map.get("props")
	props.append({"typ": "bank", "x": 1.0, "z": 1.0, "rot": 0.0})
	hist.call("record", "Test", before, cap.call("capture", map))
	var n: int = props.size()
	_tap(KEY_Z, true)
	await _frames(2)
	_check("Strg+Z nimmt zurück", (map.get("props") as Array).size() == n - 1)
	_tap(KEY_Y, true)
	await _frames(2)
	_check("Strg+Y stellt wieder her", (map.get("props") as Array).size() == n)
	_tap(KEY_Z, true)
	_tap(KEY_Z, true, true)
	await _frames(2)
	_check("Strg+Umschalt+Z wiederholt", (map.get("props") as Array).size() == n)
	_tap(KEY_Z, true)


func _test_switch() -> void:
	var scene0 := current_scene
	var t0 := Time.get_ticks_usec()
	_tap(KEY_B)
	await process_frame
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	_check("B wechselt zum Spielen", int(_bm.get("mode")) == 1 and not bool(_cam.get("active")))
	_check("Bauen → Spielen unter 0,5 s", ms < 500.0, "%.0f ms bis zum ersten Bild" % ms)
	_check(
		"Fahrzeug des Spielers steht", current_scene.get_node("DriveController").get("car") != null
	)
	# Der Ladebildschirm hält Eingaben, bis die Welt vollständig steht.
	while WorldLoadScreen.current != null:
		await process_frame
	var ready_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	_check("Ladebildschirm gibt frei", ready_ms < 8000.0, "nach %.0f ms" % ready_ms)
	await _frames(30)
	t0 = Time.get_ticks_usec()
	_tap(KEY_B)
	await process_frame
	ms = float(Time.get_ticks_usec() - t0) / 1000.0
	_check("B wechselt zurück zum Bauen", int(_bm.get("mode")) == 0 and bool(_cam.get("active")))
	_check("Spielen → Bauen unter 0,5 s", ms < 500.0, "%.0f ms bis zum ersten Bild" % ms)
	_check("Szene dieselbe (kein Neuladen)", current_scene == scene0)
