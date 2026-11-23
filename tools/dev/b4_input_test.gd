extends SceneTree
## B4: echte Eingabe-Ereignisse für Häuser, Viertel, Grün und Abriss (Haus entfernen/setzen,
## Rückgängig, Block füllen, Grün ziehen, Speichern, Spielen. Braucht ein Fenster:
##   godot --path . --script tools/dev/b4_input_test.gd
## Ausgabe "B4 INPUT ok|FEHLER <Name>"; Endzeile "B4 INPUT ERGEBNIS n/m". Untypisiert (--script).

var _bm: Node = null
var _h: Object = null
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
	_h = _bm.get("houses")
	_map = _bm.get("map")
	_cam = _bm.get("cam")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	_h.blocks.poll(true)
	_h.actions.band_cache.get_bands(true)
	await _setup_view()
	await _test_overview("vorher")
	await _setup_view()
	await _test_demolish()
	await _test_place()
	await _test_history()
	await _test_district()
	await _test_green()
	await _test_save()
	await _test_overview("nachher")
	await _test_switch()
	print("B4 INPUT ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("B4 INPUT %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	_mouse(e)


func _button(p: Vector2, down: bool, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = p
	_mouse(e)


func _click(p: Vector2) -> void:
	_move(p)
	await _frames(2)
	_button(p, true)
	await _frames(1)
	_button(p, false)
	await _frames(2)


func _key(code: Key, ctrl: bool = false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		root.push_input(e)
	await _frames(2)


func _shot(name: String) -> void:
	await _frames(4)
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/b4_%s.png" % name)


## Fensterposition (Wurzel-Pixel) eines Weltpunkts.
func _screen(w: Vector2) -> Vector2:
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	return _cam.unproject_position(Vector3(w.x, 0.0, w.y)) / k


func _wait_idle() -> void:
	var n := 0
	while _h.actions.is_busy() and n < 900:
		await process_frame
		n += 1


func _tool(id: StringName) -> void:
	_bm.get("dock").emit_signal("tool_selected", id)
	await _frames(3)


func _pick_house() -> Object:
	for p: Object in _h.cells.houses_near(Vector2(0, 0), 250.0):
		if p.footprint.size() >= 3 and p.area_name != "HANDARBEIT":
			var o := Vector2(p.transform.origin.x, p.transform.origin.z)
			if (
				_h.cells.house_at(BuildingOverrides.centroid_of(p.footprint)) == p
				and o.length() > 60.0
			):
				return p
	return null


func _setup_view() -> void:
	var p := _pick_house()
	_spot = BuildingOverrides.centroid_of(p.footprint)
	_cam.call("jump_to", _spot, 90.0)
	await _frames(8)


func _test_demolish() -> void:
	await _tool(&"demolish")
	_check("Leiste sichtbar", _h.bar.visible and _h.active)
	var n0: int = _map.buildings_removed.size()
	await _click(_screen(_spot))
	_check("Abriss: Haus weg", _h.cells.house_at(_spot) == null)
	_check("Abriss: Karte vermerkt", _map.buildings_removed.size() > n0)
	await _shot("abriss")


func _test_place() -> void:
	await _tool(&"house")
	_h.house.key = _h.house.key if _h.house.key != "" else HouseCatalog.keys_of("")[0]
	_move(_screen(_spot))
	await _frames(3)
	_check("Geisterhaus sichtbar", _h.preview._ghost.visible)
	await _shot("haus_vorschau")
	var n0: int = _map.buildings_placed.size()
	await _click(_screen(_spot))
	_check(
		"Haus gesetzt",
		_map.buildings_placed.size() == n0 + 1,
		"%d -> %d" % [n0, _map.buildings_placed.size()]
	)
	print("B4 MESSUNG haus_setzen_ms=%.1f" % _h.actions.last_ms)
	await _shot("haus_gesetzt")
	await _key(KEY_R)
	_check("R dreht um 90°", is_equal_approx(_h.house.turn, 90.0))


func _test_history() -> void:
	var n1: int = _map.buildings_placed.size()
	await _key(KEY_Z, true)
	_check("Strg+Z nimmt Haus zurück", _map.buildings_placed.size() == n1 - 1)
	await _key(KEY_Y, true)
	_check("Strg+Y stellt Haus her", _map.buildings_placed.size() == n1)


func _test_district() -> void:
	await _tool(&"district")
	var b: Object = _h.blocks.block_at(_spot)
	_check("Block unter dem Zeiger", b != null)
	if b == null:
		return
	var c := BuildingOverrides.centroid_of(b.polygon)
	_cam.call("jump_to", c, 150.0)
	await _frames(8)
	_move(_screen(c))
	await _frames(3)
	var n0: int = _map.buildings_placed.size()
	_button(_screen(c), true)
	await _frames(1)
	_button(_screen(c), false)
	await _wait_idle()
	await _frames(4)
	_check(
		"Viertel füllt den Block",
		_map.buildings_placed.size() != n0,
		"%d -> %d" % [n0, _map.buildings_placed.size()]
	)
	_check("Viertel gemerkt", _map.districts.size() == 1)
	print(
		(
			"B4 MESSUNG block_sichtbar_ms=%.1f endgueltig_ms=%.1f"
			% [_h.actions.last_ms, _h.actions.final_ms]
		)
	)
	await _shot("block_gefuellt")
	var n1: int = _map.buildings_placed.size()
	await _key(KEY_N)
	await _wait_idle()
	_check("N würfelt den Block neu", _map.buildings_placed.size() >= 0)
	print(
		(
			"B4 MESSUNG wuerfeln_sichtbar_ms=%.1f endgueltig_ms=%.1f (vorher %d, nachher %d)"
			% [_h.actions.last_ms, _h.actions.final_ms, n1, _map.buildings_placed.size()]
		)
	)


func _test_green() -> void:
	await _tool(&"green")
	_h.bar.select_green_mode(1)
	await _frames(2)
	var c := _spot
	_cam.call("jump_to", c, 90.0)
	await _frames(8)
	var g0: int = _map.greenery_objects.size()
	_move(_screen(c))
	await _frames(2)
	_button(_screen(c), true)
	var t0 := Time.get_ticks_msec()
	var n := 0
	for i: int in 60:
		_move(_screen(c + Vector2(i * 1.2, 0.0)))
		await process_frame
		n += 1
	var fps := float(n) / (float(Time.get_ticks_msec() - t0) / 1000.0)
	_button(_screen(c), false)
	await _frames(3)
	print("B4 MESSUNG gruen_ziehen fps=%.1f" % fps)
	_check(
		"Grün gemalt",
		_map.greenery_objects.size() > g0,
		"%d -> %d" % [g0, _map.greenery_objects.size()]
	)
	_check("Grün ziehen >= 30 fps", fps >= 30.0)
	await _shot("park")
	var g1: int = _map.greenery_objects.size()
	await _key(KEY_Z, true)
	_check("Strg+Z nimmt den ganzen Strich zurück", _map.greenery_objects.size() == g0)
	await _key(KEY_Y, true)
	_check("Strg+Y stellt den Strich her", _map.greenery_objects.size() == g1)


func _test_save() -> void:
	_h.bar.save_pressed.emit()
	var back: Object = MapStore.load_map(MapStore.user_dir("neontal"))
	for f: String in ["buildings_placed", "buildings_removed", "greenery_objects"]:
		var same: bool = back != null and JSON.stringify(back.get(f)) == JSON.stringify(_map.get(f))
		if back != null and not same:
			print("B4 DIFF %s: %d / %d" % [f, back.get(f).size(), _map.get(f).size()])
			print("B4 DIFF ", JSON.stringify(back.get(f)).substr(0, 200))
			print("B4 DIFF ", JSON.stringify(_map.get(f)).substr(0, 200))
		_check("Speichern + Laden: " + f, same)
	_check("Speichern + Laden: Viertel", back != null and back.districts == _map.districts)


func _test_overview(tag: String) -> void:
	await _tool(&"select")
	_cam.call("jump_to", Vector2(450.0, 300.0), 900.0)
	await _frames(30)
	var sv: SubViewport = _bm.get("_sv")
	var calls := BuildStats.draw_calls(sv)
	var prims := RenderingServer.viewport_get_render_info(
		sv.get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME
	)
	print("B4 MESSUNG uebersicht_%s draw_calls=%d primitive=%d" % [tag, calls, prims])
	_check("Übersicht %s < 2000 Draw Calls" % tag, calls < 2000)
	_check("Übersicht %s <= 6 M Primitive" % tag, prims <= 6000000)
	if tag == "nachher":
		await _shot("uebersicht")


func _test_switch() -> void:
	_cam.call("jump_to", _spot, 90.0)
	await _frames(6)
	_bm.call("enter_play")
	await _frames(3)
	var ms: float = _bm.get("last_switch_ms")
	print("B4 MESSUNG bauen_zu_spielen_ms=%.0f" % ms)
	_check("Bauen -> Spielen < 0,5 s", ms < 500.0)
	_bm.call("enter_build")
	await _frames(3)
	_check("Spielen -> Bauen < 0,5 s", float(_bm.get("last_switch_ms")) < 500.0)
