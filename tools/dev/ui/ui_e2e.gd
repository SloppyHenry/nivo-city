extends SceneTree
## Eingabetest mit echten Ereignissen (Fenster nötig, untypisiert wie b6_pad_test).
##   godot --path . --audio-driver Dummy --script tools/dev/ui/ui_e2e.gd -- menue|neu [shots]
## "menue": Neues Spiel → Neontal → spielen → speichern → Hauptmenü → laden.
## "neu":   Neue Karte bauen → Karte anlegen → spielen.
## Ausgabe "UI E2E ok|FEHLER <Name>", Endzeile "UI E2E ERGEBNIS n/m".

const Masse := preload("res://tools/dev/ui/ui_e2e_masse.gd")
const Konto := preload("res://tools/dev/abnahme/e2e_konto.gd")

var _args := OS.get_cmdline_user_args()
var _ok := 0
var _total := 0
var _shots := "shots" in _args


func _initialize() -> void:
	SaveGame.root = "user://spielstaende_e2e"
	MapLibrary.root = "user://karten_e2e"  # nie die echte Kartenbibliothek anfassen
	AvatarStore.path = "user://avatar_e2e.json"
	Konto.prepare_local()
	change_scene_to_file("res://src/ui/main_menu/main_menu.tscn")
	_run()


func _run() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	await _frames(40)
	await _sign_in_local()
	_wipe()
	if "neu" in _args:
		await _neu()
	else:
		await _menue()
	_wipe()
	print("UI E2E ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _sign_in_local() -> void:
	var mask: Node = current_scene.get_node_or_null("LoginScreen")
	_check("Anmeldemaske beim Start", mask != null)
	if mask != null:
		await _register_in(mask, "Tester", "tester@e2e.test")
		_check("Anmeldemaske: lokal angemeldet", not LocalAccounts.current.is_empty())


## In der Anmeldemaske registrieren und warten, bis sie fertig ist.
func _register_in(mask: Node, nick: String, email: String) -> void:
	await _click_node(mask.get("switch_button"))
	Konto.fill(mask, nick, email)
	await _click_node(mask.get("submit"))
	await Konto.until_gone(mask, self)


func _wipe() -> void:
	for slot: String in SaveGame.slots():
		SaveGame.delete(slot)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
		print("UI E2E ok ", name)
	else:
		print("UI E2E FEHLER ", name, " ", info)


func _key(code: Key, times: int = 1) -> void:
	for i: int in times:
		for down: bool in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = code
			e.keycode = code
			e.pressed = down
			Input.parse_input_event(e)
			Input.flush_buffered_events()
			await process_frame
		await _frames(3)


func _click_node(c: Control) -> void:
	var p := root.get_final_transform() * c.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position = p
	root.push_input(m)
	await _frames(2)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		root.push_input(e)
		await process_frame
	await _frames(3)


func _shot(name: String) -> void:
	if not _shots:
		return
	await _frames(6)
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/ui_%s.png" % name)


func _button(text: String) -> Button:
	return _find_button(root, text)


func _find_button(node: Node, text: String) -> Button:
	var b := node as Button
	if b != null and b.is_visible_in_tree():
		if b.text.strip_edges().trim_prefix("> ") == text:
			return b
	for c: Node in node.get_children():
		var f := _find_button(c, text)
		if f != null:
			return f
	return null


func _wait_world(want_play: bool) -> bool:
	for i: int in 1800:
		await process_frame
		var s := current_scene
		if s == null or not s.has_node("BuildMode"):
			continue
		var bm: Node = s.get_node("BuildMode")
		if bm.get("game") == null:
			continue
		if bm.get("mode") == (1 if want_play else 0):
			await _frames(60)
			return true
	return false


func _bm() -> Node:
	return current_scene.get_node("BuildMode")


func _car_pos() -> Vector2:
	var drive: Node = current_scene.get_node("DriveController")
	var car: Node3D = drive.get("car")
	return Vector2(car.position.x, car.position.z) if car != null else Vector2(1e9, 1e9)


func _drive_a_bit() -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.keycode = KEY_W
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _frames(150)
	e = InputEventKey.new()
	e.physical_keycode = KEY_W
	e.keycode = KEY_W
	e.pressed = false
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _frames(60)


func _menue() -> void:
	await _shot("hauptmenue")
	print("UI MESSUNG Hauptmenü fps: ", Engine.get_frames_per_second())
	var start := _button("Neues Spiel")
	_check("Eintrag Neues Spiel", start != null)
	_check("Eintrag Spiel laden", _button("Spiel laden") != null)
	_check("Eintrag Bauen", _button("Bauen") != null)
	await _click_node(start)
	await _through_editor()
	var picker := current_scene.get_node_or_null("NewGameFlow/MapPicker")
	_check("Kartenauswahl offen", picker != null)
	await _shot("kartenauswahl")
	await _key(KEY_ENTER)
	var t_start := Time.get_ticks_msec()
	var ok := await _wait_world(true)
	print(
		"UI MESSUNG Neues Spiel bis spielbereit: ",
		snappedf((Time.get_ticks_msec() - t_start) / 1000.0 - 1.0, 0.1),
		" s"
	)
	_check("Welt im Spielmodus", ok)
	if not ok:
		return
	_check("Spielwelt hat Gelände", _bm().get("terrain").get("field") != null)
	_check("Modus Auto", str(current_scene.get_node("PlayerModeSwitch").get("mode")) == "2")
	await _drive_a_bit()
	var saved := _car_pos()
	await _key(KEY_ESCAPE)
	_check("Pause offen", _bm().get("game").call("is_paused"))
	await _shot("pause")
	await _key(KEY_DOWN, 3)
	await _key(KEY_ENTER)
	_check("Speichern-Liste", root.find_child("SaveList", true, false) != null)
	await _key(KEY_DOWN, 2)
	await _shot("speichern")
	await _key(KEY_ENTER)
	var data := SaveGame.read("platz1")
	_check("Platz 1 gespeichert", not data.is_empty())
	_check(
		"Position gespeichert",
		Vector2(data["spieler"]["x"], data["spieler"]["z"]).distance_to(saved) < 2.0,
		str(data.get("spieler"))
	)
	await _key(KEY_ESCAPE)
	await _key(KEY_DOWN, 5)
	await _key(KEY_ENTER)
	for i: int in 900:
		await process_frame
		if (
			current_scene != null
			and current_scene.name == "MainMenu"
			and not root.get_node("SceneRouter").is_busy()
		):
			break
	await _frames(40)
	_check("zurück im Hauptmenü", current_scene != null and current_scene.name == "MainMenu")
	await _click_node(_button("Spiel laden"))
	await _shot("spielstaende")
	_check("Autosave vorhanden", not SaveGame.read("auto").is_empty())
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	ok = await _wait_world(true)
	_check("geladen: Spielmodus", ok)
	if ok:
		_check(
			"geladen: Position", _car_pos().distance_to(saved) < 4.0, "%s %s" % [_car_pos(), saved]
		)
		var t0 := float(_server()["uhr"]["sekunden"])
		_check("geladen: Spielzeit übernommen", t0 >= float(data["uhr"]["sekunden"]) - 0.5)
		var before := _saved_seconds("auto")
		root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		var after := _saved_seconds("auto")
		_check("Autosave beim Beenden", after >= before and after > 0.0, "%s %s" % [before, after])


## Server-Teil des laufenden Spiels (wie beim Speichern).
func _server() -> Dictionary:
	return current_scene.get_node("GameHost").call("snapshot")


func _saved_seconds(slot: String) -> float:
	var data := SaveGame.read(slot)
	return -1.0 if data.is_empty() else float(data["uhr"]["sekunden"])


## Charakter-Editor mit dem Vorschlag bestätigen.
func _through_editor() -> void:
	await _frames(10)
	var editor := current_scene.get_node_or_null("NewGameFlow/AvatarEditor")
	_check("Charakter-Editor offen", editor != null)
	if editor != null:
		await _click_node(editor.get("confirm_button"))
		await _frames(10)


func _neu() -> void:
	await _click_node(_button("Neues Spiel"))
	await _through_editor()
	var picker: Node = current_scene.get_node("NewGameFlow/MapPicker")
	var card: Control = picker.list.get_child(picker.list.get_child_count() - 1)
	_check("Karte-bauen-Eintrag", card != null)
	picker.scroll_to(card)
	await _frames(5)
	await _click_node(card)
	var ok := await _wait_world(false)
	_check("Bau-Modus offen", ok)
	if not ok:
		return
	var dlg: Control = root.find_child("NeuDialog", true, false)
	_check("Neue-Karte-Dialog offen", dlg != null and dlg.visible)
	(dlg.find_child("FeldName", true, false) as LineEdit).text = "E2E Karte"
	(dlg.find_child("FeldVorlage", true, false) as OptionButton).select(1)
	await _click_node(dlg.find_child("BtnErstellen", true, false))
	ok = await _wait_world(false)
	_check("neue Karte geladen", ok and _bm().get("map").get("map_name") == "E2E Karte")
	await _shot("bau_modus")
	await Masse.run(self)
	await _key(KEY_B)
	await _frames(60)
	var panel: Control = root.find_child("ReadyPanel", true, false)
	if panel != null and panel.visible:
		await _shot("spielbereit")
		await _click_node(panel.find_child("BtnSpielen", true, false))
		await _frames(120)
	_check(
		"Spielen auf dieser Karte",
		_bm().get("mode") == 1 and _bm().get("map").get("map_name") == "E2E Karte"
	)
	var id: String = _bm().get("maps").get("session").get("map_id")
	MapLibrary.delete_map(id)
