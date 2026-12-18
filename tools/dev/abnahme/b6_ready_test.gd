extends SceneTree
## Real input for "Ready to play?", start tool and budget (--script, untyped).
##   godot --path . --script tools/dev/abnahme/b6_ready_test.gd
## Output "B6 INPUT ok|FEHLER <Name>", final line "B6 INPUT ERGEBNIS n/m".

const B6Menu := preload("res://tools/dev/abnahme/b6_menu.gd")
var _bm: Node = null
var _b6: Object = null
var _panel: Node = null
var _map: Object = null
var _cam: Object = null
var _ok := 0
var _total := 0
var _spot := Vector2.ZERO


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _settle(300)
	if current_scene == null:
		_check("Szene geladen", false)
		_finish()
		return
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_map = _bm.get("map")
	_cam = _bm.get("cam")
	_b6 = _bm.get("b6")
	_panel = _b6.get("panel")
	await _test_panel_neontal()
	await _test_panel_errors()
	await _test_start_tool()
	await _test_budget()
	_finish()


func _finish() -> void:
	print("B6 INPUT ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _settle(n: int) -> void:
	await _frames(n)
	_bm = current_scene.get_node_or_null("BuildMode") if current_scene != null else null
	if _bm != null:
		_b6 = _bm.get("b6")
		_panel = _b6.get("panel")


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("B6 INPUT %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _click_at(p: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p
	_mouse(down)
	await _frames(2)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = p
	_mouse(up)
	await _frames(5)


func _button_rect(node: Node, text: String) -> Rect2:
	if (
		node is Button
		and node.is_visible_in_tree()
		and (node.text == text or node.tooltip_text == text)
	):
		return node.get_global_rect()
	for c: Node in node.get_children():
		var r := _button_rect(c, text)
		if r.size.x > 0.0:
			return r
	return Rect2()


func _click_button(text: String) -> bool:
	var r := _button_rect(root, text)
	if r.size.x <= 0.0:
		return false
	await _click_at(r.get_center())
	return true


func _screen(w: Vector2) -> Vector2:
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	return _cam.unproject_position(Vector3(w.x, 0.0, w.y)) / k


func _shot(name: String) -> void:
	await _frames(10)
	root.get_texture().get_image().save_png("res://.tmp/shots/b6_%s.png" % name)


func _panel_open() -> bool:
	return _panel != null and bool(_panel.get("visible"))


func _pick_spot() -> void:
	var roads_node: Object = _bm.get("roads")
	for r: Object in roads_node.editor.plan.roads:
		var a: Vector3 = r.points[0]
		var b: Vector3 = r.points[r.points.size() - 1]
		if Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) > 160.0:
			var m: Vector3 = r.points[r.points.size() / 2]
			_spot = Vector2(m.x, m.z)
			return


func _test_panel_neontal() -> void:
	_check("Panel initial zu", not _panel_open())
	_check("Prüfen im Menü Karte gefunden", await B6Menu.open_check(self))
	await _frames(20)
	_check("Panel per Maus geöffnet", _panel_open())
	# Neontal v2 is healed: no errors, playing allowed.
	_check("Neontal ohne Fehler", not MapCheck.has_errors(_panel.get("issues")))
	_check(
		"Spielen erlaubt", not (_panel.get_node("Inhalt/BtnZeile/BtnSpielen") as Button).disabled
	)
	_check(
		"Prüfung < 200 ms",
		float(_panel.get("last_check_ms")) < 200.0,
		"%.1f ms" % float(_panel.get("last_check_ms"))
	)
	await _shot("spielbereit")
	await _click_button("Schließen")
	await _frames(20)
	_check("Panel geschlossen", not _panel_open())


func _has_text(part: String) -> bool:
	if _panel == null:
		return false
	var list: Node = _panel.get_node_or_null("Inhalt/ScrollMaengel/ListeMaengel")
	if list == null:
		return false
	for c: Node in list.get_children():
		for l: Node in c.get_children():
			if l is Label and part.to_lower() in l.text.to_lower():
				return true
	return false


func _test_panel_errors() -> void:
	var old_start: Dictionary = (_map.get("player_start") as Dictionary).duplicate(true)
	_map.set("player_start", {"x": 15000.0, "z": 15000.0, "rot": 0.0})
	B6Island.add(_map)
	_panel.call("refresh")
	await _frames(10)
	_check("Fehler: Start fehlt", _has_text("Start"))
	var btn: Button = _panel.get_node_or_null("Inhalt/BtnZeile/BtnSpielen") as Button
	_check("Spielen gesperrt bei Fehlern", btn != null and btn.disabled)
	_cam.call("jump_to", Vector2.ZERO, 500.0)
	await _frames(20)
	var before: Vector2 = _cam.get("target")
	var index := -1
	var issues: Array = _panel.get("issues")
	for i: int in issues.size():
		if (
			is_finite((issues[i] as Dictionary).get("where", Vector2.INF).x)
			and str((issues[i] as Dictionary).get("id", "")) != "kein_start"
		):
			index = i
	var jump: Button = null
	if index >= 0:
		jump = (
			_panel.get_node_or_null(
				(
					"Inhalt/ScrollMaengel/ListeMaengel/EintragMangel_%d/BtnHinspringen_%d"
					% [index, index]
				)
			)
			as Button
		)
	_check("Hinspringen-Knopf vorhanden", jump != null)
	if jump != null:
		jump.pressed.emit()
		await _frames(40)
		var after: Vector2 = _cam.get("target")
		_check(
			"Kamera fliegt zum Mangel",
			before.distance_to(after) > 0.5,
			"%.1f m" % before.distance_to(after)
		)
	await _click_button("Schließen")
	await _frames(20)
	B6Island.remove(_map)
	_map.set("player_start", old_start)


func _test_start_tool() -> void:
	_pick_spot()
	_cam.call("jump_to", _spot, 220.0)
	await _frames(20)
	_bm.get("dock").emit_signal("tool_selected", &"start")
	await _frames(10)
	_check("Start-Werkzeug aktiv", bool(_b6.get("start_tool").get("active")))
	_map.set("player_start", {"x": 0.0, "z": 0.0, "rot": 0.0})
	_move(_screen(_spot))
	await _frames(5)
	await _click_at(_screen(_spot))
	await _frames(10)
	var start: Dictionary = _map.get("player_start")
	_check("Start auf Straße gesetzt", bool(start.get("gesetzt", false)), str(start))
	_check(
		"Start liegt nahe Klick",
		Vector2(float(start.get("x", 0.0)), float(start.get("z", 0.0))).distance_to(_spot) < 80.0
	)
	await _shot("spielerstart")
	_bm.call("undo")
	await _frames(10)
	_check(
		"Undo entfernt Start",
		not bool((_map.get("player_start") as Dictionary).get("gesetzt", false))
	)
	_bm.call("redo")
	await _frames(10)
	_check("Redo setzt Start", bool((_map.get("player_start") as Dictionary).get("gesetzt", false)))
	var far := _spot + Vector2(4000.0, 4000.0)
	await _click_at(_screen(far))
	await _frames(10)
	_check(
		"Fernklick ändert nichts",
		bool((_map.get("player_start") as Dictionary).get("gesetzt", false))
	)
	_panel.call("refresh")
	await _frames(5)
	_check("kein_start verschwunden", not _has_id("kein_start"))


func _has_id(id: String) -> bool:
	for e: Dictionary in _panel.get("issues"):
		if str(e.get("id", "")) == id:
			return true
	return false


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	_mouse(e)


func _test_budget() -> void:
	var bar: Node = _b6.get("budget")
	_check(
		"Budget-Prozent sichtbar",
		(
			bar != null
			and str((bar.get_node_or_null("BudgetText") as Label).text).begins_with("Budget ")
		)
	)
	_check(
		"Messung < 5 ms",
		float(bar.get("last_measure_ms")) < 5.0,
		"%.2f ms" % float(bar.get("last_measure_ms"))
	)
	bar.call("show_values", 120.0, "künstliche Last")
	await _frames(10)
	var fill: ColorRect = bar.get_node_or_null("BudgetFill") as ColorRect
	_check(
		"Rot über 100 %",
		(
			fill != null
			and fill.color.is_equal_approx(load("res://src/core/neon_palette.gd").SIGNAL_RED)
		)
	)
	await _shot("budget")
	bar.call("refresh", _map, int(_bm.get("generated_count")))
	_b6.call("set_generated_count", int(_bm.get("generated_count")))
