extends "res://tools/dev/abnahme/g2_pad_basis.gd"
## G2.8: Menüs, Editor, Spiel und Pause nur mit simulierten Gamepad-Eingaben (1280×800).
##   godot --path . --audio-driver Dummy --resolution 1280x800 --script tools/dev/abnahme/g2_pad.gd \
##     -- menue
## Bilder: `.gyro_tmp/shots/g28_*.png`.


func _save(name: String) -> void:
	await _frames(10)
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/g28_%s.png" % name)


func _menue() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	await _frames(40)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_UP)
	_check("Hauptmenü: Gamepad-Hinweis", await _hint_is_pad(current_scene))
	_check("Hauptmenü: alles erreichbar", (await _unreachable(current_scene)).is_empty())
	await _key(KEY_SHIFT)
	var hint := current_scene.get_node("%Hint") as Label
	_check("Tastatur schaltet Hinweis zurück", "Enter" in hint.text, hint.text)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_UP)
	await _save("hauptmenue")
	await _login_pad()
	await _multiplayer()
	await _settings("Einstellungen", "einstellungen")
	await _load_list()
	if not await _editor():
		return
	await _game()


## Anmeldemaske (G1d) mit dem Gamepad: Hinweis, jedes Feld erreichbar, Umschalten per A.
func _login_pad() -> void:
	var mask: Node = load("res://src/ui/menu/login_screen.gd").call("local")
	current_scene.add_child(mask)
	await _frames(10)
	_check("Anmeldung: Gamepad-Hinweis", await _hint_is_pad(mask))
	_check("Anmeldung: alles erreichbar", (await _unreachable(mask)).is_empty())
	_check("Anmeldung: Umschalten per A", await _press("Neues Konto anlegen …"))
	await _frames(5)
	_check("Registrieren: alles erreichbar", (await _unreachable(mask)).is_empty())
	await _save("anmeldung")
	mask.queue_free()
	(current_scene.get_node("%StartButton") as Control).grab_focus()
	await _frames(5)


func _multiplayer() -> void:
	await _press("Mehrspieler")
	await _frames(10)
	var screen := current_scene.get_node_or_null("MultiplayerScreen")
	_check("Mehrspieler offen", screen != null)
	if screen == null:
		return
	var missing := await _unreachable(screen)
	_check("Mehrspieler: alles erreichbar", missing.is_empty(), str(missing))
	_check("Mehrspieler: Gamepad-Hinweis", await _hint_is_pad(screen))
	await _save("mehrspieler")
	var port: LineEdit = screen.get("port_edit")
	var before := port.text
	await _go(port)
	await _pad(JOY_BUTTON_A)
	var keyboard := screen.get_parent().get_node_or_null("PadKeyboard")
	if keyboard == null:
		keyboard = root.find_child("PadKeyboard", true, false)
	_check("Port: Tastatur offen", keyboard != null)
	await _pad(JOY_BUTTON_X, 5)
	await _pad(JOY_BUTTON_B)
	_check("B bricht ab, Menü bleibt", port.text == before and is_instance_valid(screen))
	_check("Fokus zurück im Feld", _focus() == port)
	await _pad(JOY_BUTTON_B)
	await _frames(10)
	_check("B schließt Mehrspieler", current_scene.get_node_or_null("MultiplayerScreen") == null)


func _settings(entry: String, shot: String) -> void:
	await _press(entry)
	await _frames(15)
	var menu := root.find_child("SettingsMenu", true, false)
	_check(shot + " offen", menu != null)
	if menu == null:
		return
	for i: int in 4:
		var missing := await _unreachable(menu)
		_check("%s Reiter %d erreichbar" % [shot, i + 1], missing.is_empty(), str(missing))
		await _save("%s_%d" % [shot, i + 1])
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _pad(JOY_BUTTON_B)
	await _frames(15)
	_check(shot + " mit B zu", root.find_child("SettingsMenu", true, false) == null)


func _load_list() -> void:
	await _press("Spiel laden")
	await _frames(10)
	var list := current_scene.get_node_or_null("SaveList")
	_check("Spielstände offen", list != null)
	await _save("spielstaende")
	await _pad(JOY_BUTTON_B)
	await _frames(10)
	_check("B schließt Spielstände", current_scene.get_node_or_null("SaveList") == null)


func _editor() -> bool:
	await _press("Neues Spiel")
	await _frames(40)
	var editor := current_scene.get_node_or_null("NewGameFlow/AvatarEditor")
	_check("Editor offen", editor != null)
	if editor == null:
		return false
	var panel: Node = editor.get("panel")
	var first: String = panel.get("current")
	var seen := {}
	var missing: Array[String] = []
	for i: int in 10:
		seen[panel.get("current")] = true
		missing.append_array(await _unreachable(editor))
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check("RB wechselt alle Kategorien", seen.size() >= 9 and panel.get("current") != "")
	_check("Editor: alles erreichbar", missing.is_empty(), str(missing))
	await _pad(JOY_BUTTON_LEFT_SHOULDER, 10)
	_check("LB führt zurück", panel.get("current") == first, panel.get("current"))
	var body: Node3D = editor.call("preview")
	var yaw := body.rotation.y
	await _axis(JOY_AXIS_RIGHT_X, 1.0, 30)
	_check("rechter Stick dreht Figur", absf(body.rotation.y - yaw) > 0.3)
	_check("Editor: Gamepad-Hinweis", await _hint_is_pad(editor))
	await _save("editor")
	await _name(editor)
	await _pad(JOY_BUTTON_START)
	await _frames(15)
	var picker := current_scene.get_node_or_null("NewGameFlow/MapPicker")
	_check("Start bestätigt, Kartenwahl", picker != null)
	await _save("kartenwahl")
	await _pad(JOY_BUTTON_A)
	var ok := await _wait_world(true)
	_check("A startet die Welt", ok)
	return ok


func _name(editor: Node) -> void:
	var edit: LineEdit = editor.get("name_edit")
	_check("Namensfeld erreichbar", await _go(edit))
	await _pad(JOY_BUTTON_A)
	var keyboard: Node = editor.get_parent().find_child("PadKeyboard", true, false)
	if keyboard == null:
		keyboard = root.find_child("PadKeyboard", true, false)
	_check("Bildschirmtastatur offen", keyboard != null)
	if keyboard == null:
		return
	await _pad(JOY_BUTTON_X, 16)
	for label: String in ["n", "e", "o"]:
		await _go(_button(label))
		await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_Y)
	await _go(_button("7"))
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	_check("Fokus bleibt in der Tastatur", keyboard.is_ancestor_of(_focus()))
	await _save("tastatur")
	await _pad(JOY_BUTTON_START)
	_check("Name getippt", edit.text == "neo 7", edit.text)
	_check("Fokus zurück im Namen", _focus() == edit)


func _game() -> void:
	while WorldLoadScreen.current != null:
		await process_frame
	await _frames(90)
	var modes := current_scene.get_node("PlayerModeSwitch")
	_check("Start im Auto", modes.get("mode") == 2)
	var before := _car_pos()
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0, 120)
	_check("RT: Gas", _car_pos().distance_to(before) > 1.0)
	await _hold(JOY_BUTTON_X, 200)
	await _save("auto")
	await _pad(JOY_BUTTON_Y)
	await _frames(3)
	_check("Y: aussteigen", modes.get("mode") == 1, str(modes.get("mode")))
	await _pad(JOY_BUTTON_BACK)
	await _frames(20)
	await _pad(JOY_BUTTON_BACK)
	await _frames(30)
	_check("View: zu Fuß", modes.get("mode") == 1, str(modes.get("mode")))
	var avatar: Node3D = modes.get("avatar")
	if avatar != null:
		var at := avatar.position
		var cam: Camera3D = avatar.get("camera")
		var view := cam.global_basis
		await _axis(JOY_AXIS_RIGHT_X, 1.0, 40)
		_check("R-Stick dreht Kamera", not cam.global_basis.is_equal_approx(view))
		await _axis(JOY_AXIS_LEFT_Y, -1.0, 90)
		_check("L-Stick läuft", avatar.position.distance_to(at) > 0.5)
	await _save("zu_fuss")
	await _pad(JOY_BUTTON_B)
	await _frames(20)
	var paused: bool = _bm().get("game").call("is_paused")
	print("UI INFO B zu Fuß: Modus ", modes.get("mode"), " Pause ", paused)
	if paused:
		await _pad(JOY_BUTTON_B)
		await _frames(10)
	if modes.get("mode") == 1:
		await _pad(JOY_BUTTON_BACK)
		await _frames(10)
	_check("zurück im Vogel", modes.get("mode") == 0)
	await _pause()


func _pause() -> void:
	var game: Node = _bm().get("game")
	await _pad(JOY_BUTTON_START)
	await _frames(15)
	_check("Start: Pause", game.call("is_paused"))
	var menu := root.find_child("PauseMenu", true, false)
	var missing := await _unreachable(menu)
	_check("Pause: alles erreichbar", missing.is_empty(), str(missing))
	_check("Pause: Gamepad-Hinweis", await _hint_is_pad(menu))
	await _save("pause")
	await _settings("Einstellungen", "pause_einstellungen")
	_check("danach noch Pause", game.call("is_paused"))
	await _pad(JOY_BUTTON_B)
	await _frames(15)
	_check("B: weiter", not game.call("is_paused"))
	await _pad(JOY_BUTTON_START)
	await _pad(JOY_BUTTON_START)
	_check("Start öffnet und schließt", not game.call("is_paused"))
	await _pad(JOY_BUTTON_START)
	await _press("Hauptmenü")
	for i: int in 900:
		await process_frame
		if current_scene != null and current_scene.name == "MainMenu":
			break
	await _frames(40)
	_check("zurück im Hauptmenü", current_scene.name == "MainMenu" and _focus() != null)
