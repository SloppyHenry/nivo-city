extends SceneTree
## Window run for the map editor frame (start through tools/dev/start.gd, untyped):
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/editor_karten_test.gd
## Editor without play HUD and weather (forced snow), the "Neue Karte" dialog with its
## picture, creating a map by mouse, the preview (spot, Tab, Esc) and zoom to the mouse.
## Output "EK ok|FEHLER <name>", final line "EK ERGEBNIS n/m"; pictures in res://.tmp/shots/.

const ROOT := "user://karten_fenster_test"
var _bm: Node = null
var _ok := 0
var _total := 0


func _initialize() -> void:
	Engine.set_meta(&"weather_forced", "schnee")
	MapLibrary.root = ROOT
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _settle(300)
	if _bm == null:
		_check("Szene geladen", false)
		_finish()
		return
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	Settings.data.display.show_fps = true
	Settings.changed.emit(&"display")
	await _frames(30)
	await _test_editor_calm()
	await _test_zoom()
	await _test_dialog()
	await _test_create()
	await _test_preview()
	_finish()


func _finish() -> void:
	MapLibrary.delete_map("fenstertest")
	MapLibrary.root = MapStore.USER_ROOT
	print("EK ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _settle(n: int) -> void:
	await _frames(n)
	_bm = current_scene.get_node_or_null("BuildMode") if current_scene != null else null


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("EK %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _shot(name: String) -> void:
	await _frames(10)
	root.get_texture().get_image().save_png("res://.tmp/shots/ek_%s.png" % name)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(3)


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _click(node: Control) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = node.get_global_rect().get_center()
		_mouse(e)
		await _frames(3)


func _world() -> Node:
	return _bm.get_parent()


func _test_editor_calm() -> void:
	var hud := _world().get_node("Hud") as CanvasLayer
	_check("Kein Spiel-HUD im Editor", not hud.visible)
	var weather := get_first_node_in_group(WeatherView.GROUP)
	_check("Kein Schnee im Editor", weather != null and float(weather.now["schnee"]) == 0.0)
	var life := _world().get_node("PixelViewport/SubViewport/Scene3D/CityLife")
	var cars: Node3D = life.get("vehicles")
	var people: Node3D = life.get("citizens")
	_check("Keine Autos im Editor", cars == null or not cars.visible)
	_check("Keine Menschen im Editor", people == null or not people.visible)
	var parked := get_nodes_in_group(&"parked_cars").any(
		func(n: Node) -> bool: return (n as Node3D).is_visible_in_tree()
	)
	_check("Keine parkenden Autos im Editor", not parked)
	var fps := get_first_node_in_group(FpsOverlay.GROUP) as Control
	var bar := _bm.get("dock").find_child("LeisteOben", true, false) as Control
	var clear := fps == null or fps.get_global_rect().position.y >= bar.get_global_rect().end.y
	_check("FPS-Anzeige unter der Leiste", clear)
	await _shot("editor")


## Zoom to the mouse: the ground point under the cursor stays put while the height glides.
func _test_zoom() -> void:
	var cam: Object = _bm.get("cam")
	cam.call("jump_to", Vector2.ZERO, 300.0)
	await _frames(10)
	var screen := root.get_visible_rect().size * Vector2(0.7, 0.4)
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	var before: Variant = cam.call("ground_point", screen * k)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP
	e.pressed = true
	e.position = screen * k
	var drift := 0.0
	for i: int in 3:
		cam.call("handle_input", e)
		for f: int in 6:
			await process_frame
			var now: Variant = cam.call("ground_point", screen * k)
			if before != null and now != null:
				drift = maxf(drift, (now as Vector2).distance_to(before as Vector2))
	await _frames(40)
	var h := float(cam.get("height"))
	_check("Zoom zum Mauszeiger ruhig", before != null and drift < 3.0, "Drift %.2f m" % drift)
	_check("Zoom kam an", h < 300.0, "%.0f m" % h)


func _test_dialog() -> void:
	var maps: Object = _bm.get("maps")
	maps.call("open_new")
	await _frames(60)
	var dlg := root.find_child("NeuDialog", true, false) as Control
	_check("Dialog offen", dlg != null and dlg.visible)
	var field := dlg.find_child("FeldName", true, false) as LineEdit
	_check("Name leer mit Platzhalter", field.text == "" and field.placeholder_text == "Kartenname")
	var view := dlg.find_child("Vorschau", true, false)
	_check("Vorschaubild gezeichnet", not (view.get("shown") as Dictionary).is_empty())
	var fits := root.get_visible_rect().encloses(dlg.get_global_rect())
	_check("Dialog passt ins Fenster", fits, str(dlg.get_global_rect()))
	await _shot("neue_karte_leer")
	await _click(dlg.find_child("Weiter_vorlage", true, false) as Control)
	await _click(dlg.find_child("Weiter_vorlage", true, false) as Control)
	await _click(dlg.find_child("Weiter_vorlage", true, false) as Control)
	(dlg.find_child("FeldSeed", true, false) as SpinBox).value = 654321.0
	await _frames(120)
	var shown: Dictionary = view.get("shown")
	_check("Vorschau folgt Vorlage und Seed", shown.get("seed") == 654321, str(shown))
	await _click(dlg.find_child("Weiter_groesse", true, false) as Control)
	await _frames(120)
	await _shot("neue_karte_mittel")
	await _click(dlg.find_child("Zurueck_groesse", true, false) as Control)
	await _frames(60)
	field.text = "Fenstertest"
	field.text_changed.emit(field.text)
	_check("Vorlage per Klick gewählt", shown.get("kind") == &"generiert", str(shown))
	await _shot("neue_karte_gelaende")


func _test_create() -> void:
	var dlg := root.find_child("NeuDialog", true, false) as Control
	await _click(dlg.find_child("BtnErstellen", true, false) as Control)
	await _settle(400)
	var id := ""
	if _bm != null:
		id = str(_bm.get("maps").get("session").get("map_id"))
	_check("Neue Karte angelegt und geladen", id == "fenstertest", id)
	var file := MapLibrary.user_dir("fenstertest").path_join(MapData.FILE)
	_check("karte.json geschrieben", FileAccess.file_exists(file))
	await _frames(30)


func _test_preview() -> void:
	if _bm == null:
		return
	var cam: Object = _bm.get("cam")
	var spot := Vector2(60.0, -40.0)
	cam.call("jump_to", spot, 120.0)
	BuildPreview.last_edit = spot + Vector2(10.0, 5.0)
	await _frames(20)
	await _key(KEY_F5)
	await _frames(60)
	_check("Vorschau läuft", bool(_bm.get("preview")))
	var modes: Object = _world().get_node("PlayerModeSwitch")
	var at: Vector2 = modes.call("spot")
	var near := at.distance_to(spot + Vector2(10.0, 5.0)) < 1.0
	_check("Vorschau startet an der Bearbeitungsstelle", near, str(at))
	_check("Leiste der Vorschau", _world().get_node_or_null("Hud/VorschauLeiste") != null)
	var own: Node3D = _world().get_node("DriveController").get("own")
	var free := own == null or Vector2(own.position.x, own.position.z).distance_to(at) > 3.0
	_check("Eigenes Auto steht neben dem Avatar", free)
	await _shot("vorschau_avatar")
	await _key(KEY_TAB)
	await _frames(30)
	var cam3d := (_bm.get("_sv") as SubViewport).get_camera_3d()
	_check("Tab: Vogelperspektive", BuildPreview.bird and cam3d is DebugCamera, str(cam3d))
	await _shot("vorschau_vogel")
	await _key(KEY_TAB)
	await _frames(20)
	_check("Tab: zurück zum Avatar", not BuildPreview.bird)
	await _key(KEY_ESCAPE)
	await _frames(30)
	_check("Esc: zurück im Editor", int(_bm.get("mode")) == BuildSwitch.Mode.BAUEN)
	_check("Kein Pausenmenü", not paused)
	_check("Leiste weg", _world().get_node_or_null("Hud/VorschauLeiste") == null)
	own = _world().get_node("DriveController").get("own")
	_check("Eigenes Auto im Editor weg", own == null or not own.visible)
	var view := get_first_node_in_group(WeatherView.GROUP)
	_check("Keine Flocken nach der Vorschau", not (view.get("_precip") as Node3D).visible)
	await _shot("editor_neue_karte")
