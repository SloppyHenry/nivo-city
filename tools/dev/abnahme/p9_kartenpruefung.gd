extends SceneTree
## Window test of the map check (--script, untyped): opens the list from the "Karte" menu,
## chooses a finding with the mouse and with the gamepad, checks the camera jump and the
## mark; opens "Ältere Stände". Steam Deck profile: environment variable SteamDeck=1.
##   godot --path . --script tools/dev/abnahme/p9_kartenpruefung.gd
## Output "P9 ok|FEHLER <Name>", last line "P9 ERGEBNIS n/m".

const B6Menu := preload("res://tools/dev/abnahme/b6_menu.gd")
const B6Island := preload("res://tools/dev/abnahme/b6_island.gd")
var _bm: Node = null
var _panel: Node = null
var _cam: Object = null
var _map: Object = null
var _ok := 0
var _total := 0


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _frames(300)
	_bm = current_scene.get_node_or_null("BuildMode") if current_scene != null else null
	if _bm == null:
		_check("Szene geladen", false)
		_finish()
		return
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_cam = _bm.get("cam")
	_map = _bm.get("map")
	_panel = _bm.get("b6").get("panel")
	var deck: bool = _bm.get("dock").get("ui_scale") > 1.0
	print("P9 Profil: %s" % ("Steam Deck" if deck else "Desktop"))
	B6Island.add(_map)
	await _test_mouse()
	await _test_pad()
	await _test_versions()
	B6Island.remove(_map)
	_finish()


func _finish() -> void:
	print("P9 ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	_ok += 1 if cond else 0
	print("P9 %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _wait_result() -> void:
	var job: Object = _panel.get("job")
	for i: int in 120:
		await _frames(1)
		if not job.call("busy") and not bool(job.get("stale")):
			break
	await _frames(5)


## Index of the first finding with a place.
func _placed() -> int:
	var issues: Array = _panel.get("issues")
	for i: int in issues.size():
		if is_finite(((issues[i] as Dictionary)["where"] as Vector2).x):
			return i
	return -1


func _jump_ok(name: String, index: int, before: Vector2) -> void:
	await _frames(60)
	var where: Vector2 = (_panel.get("issues")[index] as Dictionary)["where"]
	var after: Vector2 = _cam.get("target")
	_check(
		name,
		after.distance_to(where) < before.distance_to(where) - 1.0,
		"%.0f m" % after.distance_to(where)
	)
	var mark: Node3D = _panel.get("marker")
	_check(
		name + ": markiert",
		mark.visible and Vector2(mark.position.x, mark.position.z).distance_to(where) < 0.5
	)


func _test_mouse() -> void:
	_check("Karte prüfen im Menü", await B6Menu.open_check(self))
	await _wait_result()
	_check("Fenster offen", _panel.visible)
	var count: int = (_panel.get("issues") as Array).size()
	_check(
		"Funde in der Liste", count > 0, "%d Funde, %.1f ms" % [count, _panel.get("last_check_ms")]
	)
	var i := _placed()
	_check("Fund mit Ort", i >= 0)
	if i < 0:
		return
	_cam.call("jump_to", Vector2.ZERO, 400.0)
	await _frames(10)
	var before: Vector2 = _cam.get("target")
	var row: Control = _panel.get_node("Inhalt/ScrollMaengel/ListeMaengel/EintragMangel_%d" % i)
	await _click(row.get_global_rect().get_center())
	await _jump_ok("Maus: Kamera fährt hin", i, before)
	_panel.call("close")
	await _frames(10)


func _test_pad() -> void:
	await _joy(JOY_BUTTON_DPAD_UP)
	await _wait_result()
	_check("Pad: Steuerkreuz ↑ öffnet die Liste", _panel.visible)
	var i := _placed()
	if i < 0:
		return
	_cam.call("jump_to", Vector2.ZERO, 400.0)
	await _frames(10)
	var before: Vector2 = _cam.get("target")
	for k: int in i:
		await _joy(JOY_BUTTON_DPAD_DOWN)
		await _frames(25)
	var focus := root.gui_get_focus_owner()
	_check(
		"Pad: Fund fokussiert", focus != null and focus.name == "EintragMangel_%d" % i, str(focus)
	)
	await _joy(JOY_BUTTON_A)
	_check("Pad: Fund gewählt", int(_panel.get("selected")) == i)
	await _jump_ok("Pad: Kamera fährt hin", i, before)
	await _joy(JOY_BUTTON_B)
	_check("Pad: B schließt", not _panel.visible)


func _test_versions() -> void:
	var maps: Object = _bm.get("maps")
	maps.get("autosave").call("backup", "vor_gelaende")
	maps.get("autosave").call("shutdown")
	maps.call("open_versions")
	await _frames(10)
	var dlg: Control = maps.get("versions")
	_check("Ältere Stände offen", dlg.visible)
	_check("Sicherung gelistet", (dlg.get("versions") as Array).size() > 0)
	await _joy(JOY_BUTTON_B)
	_check("Ältere Stände: B schließt", not dlg.visible)


func _joy(index: int) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = index
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await _frames(12)


func _button_rect(node: Node, text: String) -> Rect2:
	if node is Button and node.is_visible_in_tree() and node.text == text:
		return node.get_global_rect()
	for c: Node in node.get_children():
		var r := _button_rect(c, text)
		if r.size.x > 0.0:
			return r
	return Rect2()


## For [code]b6_menu.gd[/code]: clicks the visible button with [param text].
func _click_button(text: String) -> bool:
	var r := _button_rect(root, text)
	if r.size.x <= 0.0:
		return false
	await _click(r.get_center())
	return true


func _click(p: Vector2) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p * k
		e.global_position = e.position
		Input.parse_input_event(e)
		await _frames(3)
