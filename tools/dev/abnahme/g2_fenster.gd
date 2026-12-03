extends "res://tools/dev/ui/ui_e2e.gd"
## Abnahme G2 im Fenster, nur mit Tastatur und Gamepad: Neues Spiel → Editor → Name →
## Karte → Welt. Bilder `.gyro_tmp/shots/g2_*.png`.
##   godot --path . --audio-driver Dummy --resolution 1280x720 --script tools/dev/abnahme/g2_fenster.gd

const STORE := "user://avatar_e2e.json"


func _menue() -> void:
	DirAccess.remove_absolute(STORE)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	if not await _new_game():
		return
	await _in_world()
	await _on_foot()
	await _change_look()
	DirAccess.remove_absolute(STORE)


const SECOND_PLACE := Vector2(120.0, -40.0)


## Zu Fuß an zwei Stellen: Figur laut Server-Profil, Clips stehen/gehen/rennen.
func _on_foot() -> void:
	var modes := current_scene.get_node("PlayerModeSwitch")
	await _key(KEY_E)
	await _frames(60)
	_check("zu Fuß", int(modes.get("mode")) == 1, str(modes.get("mode")))
	var client := current_scene.get_node("GameClient")
	var wanted: Dictionary = client.get("state").get("avatar")
	var body: Node = modes.get("avatar").get("body")
	_check(
		"Figur wie beim Server",
		not wanted.is_empty() and body.get("config").call("to_dict") == wanted,
		"%s / %s" % [wanted, body.get("config").call("to_dict")]
	)
	await _look(modes, "stehen", "stehen")
	Input.action_press(&"move_forward")
	await _frames(60)
	await _look(modes, "gehen", "gehen")
	Input.action_press(&"avatar_run")
	await _frames(60)
	await _look(modes, "rennen", "rennen")
	Input.action_release(&"move_forward")
	Input.action_release(&"avatar_run")
	await _key(KEY_G)
	var camera: Object = modes.get("_camera")
	camera.set("target", Vector3(SECOND_PLACE.x, 0.0, SECOND_PLACE.y))
	await _frames(90)
	await _key(KEY_G)
	await _frames(60)
	await _look(modes, "ort2", "stehen")
	await _front(modes.get("avatar"))


func _look(modes: Node, shot: String, clip: String) -> void:
	var motion: Object = modes.get("avatar").get("body").get("motion")
	var now := str(motion.get("_player").current_animation)
	_check("Clip " + clip, now.ends_with(clip), now)
	await _shot_always("fuss_" + shot)


## Von vorn: Monitorgesicht mit dem gewählten Ausdruck.
func _front(figure: Node3D) -> void:
	figure.set_physics_process(false)
	var camera: Camera3D = figure.get("camera")
	var ahead := figure.global_basis.z
	camera.global_position = figure.global_position + ahead * 2.2 + Vector3(0.0, 1.7, 0.0)
	camera.look_at(figure.global_position + Vector3(0.0, 1.35, 0.0))
	await _shot_always("fuss_vorn")


## „Aussehen ändern“ im Pausemenü; die Änderung übersteht Speichern und Laden.
func _change_look() -> void:
	var modes := current_scene.get_node("PlayerModeSwitch")
	modes.get("avatar").set_physics_process(true)
	var before := _worn()
	await _open_pause()
	await _shot_always("pause")
	await _click_node(_button("Aussehen ändern"))
	await _frames(40)
	var editor := _editor()
	_check("Editor über der Welt", editor != null and paused)
	_check("Name gesperrt", not (editor.get("name_edit") as LineEdit).editable)
	await _click_node(_button("ZUFALL"))
	await _frames(60)
	await _shot_always("pause_editor")
	var chosen: Dictionary = editor.get("config").call("to_dict")
	await _click_node(_button("ÜBERNEHMEN"))
	var changed := func() -> bool: return _worn() == chosen
	_check(
		"Figur geändert", await _until(changed) and chosen != before, "%s / %s" % [chosen, _worn()]
	)
	_check("weitergespielt", not paused)
	await _key(KEY_F5)
	await _frames(30)
	var saved := SaveGame.read("schnell")
	_check("F5 gespeichert", not saved.is_empty())
	await _key(KEY_F9)
	await _frames(30)
	if not await _enter_world("F9: Welt geladen"):
		return
	var kept := func() -> bool: return _client_avatar() == chosen
	_check("nach dem Laden behalten", await _until(kept), str(_client_avatar()))
	await _key(KEY_E)
	await _frames(60)
	_check("Figur nach dem Laden", _worn() == chosen)
	await _shot_always("fuss_nach_laden")


## Esc führt zuerst in den Vogel, dann ins Pausemenü.
func _open_pause() -> void:
	for i: int in 3:
		if _button("Aussehen ändern") != null:
			break
		await _key(KEY_ESCAPE)
		await _frames(15)
	_check("Pausemenü offen", _button("Aussehen ändern") != null)


func _client_avatar() -> Dictionary:
	var client := current_scene.get_node_or_null("GameClient")
	return {} if client == null else client.get("state").get("avatar")


## Konfiguration der sichtbaren Figur; ohne Figur (Vogel) die des Servers.
func _worn() -> Dictionary:
	var figure: Node = current_scene.get_node("PlayerModeSwitch").get("avatar")
	if figure == null:
		return _client_avatar()
	return figure.get("body").get("config").call("to_dict")


## Editor bedienen und die Karte wählen; true, wenn die Welt im Spielmodus steht.
func _new_game() -> bool:
	_check("Start mit Enter", root.gui_get_focus_owner() == _button("Neues Spiel"))
	await _key(KEY_ENTER)
	await _frames(40)
	var editor := _editor()
	_check("Editor offen", editor != null)
	if editor == null:
		return false
	_check("Fokus auf Kategorie", _focus_text().to_upper().ends_with("KOPF"), _focus_text())
	await _shot_always("editor")
	await _bad_name(editor)
	await _choose(editor)
	var name_edit: LineEdit = editor.get("name_edit")
	name_edit.grab_focus()
	name_edit.text = "Mira Neon"
	name_edit.text_changed.emit(name_edit.text)
	await _key(KEY_ENTER)
	await _frames(10)
	var picker := current_scene.get_node_or_null("NewGameFlow/MapPicker")
	_check("Enter im Namen führt zur Karte", picker != null)
	await _key(KEY_ESCAPE)
	await _frames(10)
	_check("Zurück in den Editor", _editor() != null and _editor().visible)
	await _key(KEY_ESCAPE)
	await _frames(10)
	_check("Zurück ins Hauptmenü", current_scene.get_node_or_null("NewGameFlow") == null)
	_check("Fokus wieder auf Start", root.gui_get_focus_owner() == _button("Neues Spiel"))
	await _pad(JOY_BUTTON_A)
	await _frames(30)
	await _pad(JOY_BUTTON_A)
	_check("Gamepad: Editor wieder offen", _editor() != null)
	(_editor().get("confirm_button") as Button).grab_focus()
	await _pad(JOY_BUTTON_A)
	await _frames(10)
	_check("Gamepad: Karte", current_scene.get_node_or_null("NewGameFlow/MapPicker") != null)
	await _pad(JOY_BUTTON_A)
	return await _enter_world("Welt im Spielmodus")


## Ein ungültiger Name sperrt „Weiter“.
func _bad_name(editor: Node) -> void:
	var name_edit: LineEdit = editor.get("name_edit")
	var before := name_edit.text
	name_edit.text = "x!"
	name_edit.text_changed.emit("x!")
	name_edit.grab_focus()
	await _key(KEY_ENTER)
	await _frames(10)
	var blocked: bool = (editor.get("confirm_button") as Button).disabled
	var stayed := current_scene.get_node_or_null("NewGameFlow/MapPicker") == null
	_check("ungültiger Name nicht bestätigbar", blocked and stayed)
	await _shot_always("editor_name_ungueltig")
	name_edit.text = before
	name_edit.text_changed.emit(before)


## Kategorien und Optionen mit Tasten und Gamepad; danach „Zufall“.
func _choose(editor: Node) -> void:
	var panel: Node = editor.get("panel")
	(panel as Object).call("focus_tab", "kopf")
	await _key(KEY_E, 3)
	await _frames(40)
	_check(
		"E wechselt die Kategorie", panel.get("current") == "oberteil", str(panel.get("current"))
	)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	_check("LB zurück", panel.get("current") == "haare", str(panel.get("current")))
	await _key(KEY_RIGHT)
	var before: String = _focus_text()
	await _key(KEY_DOWN, 4)
	await _key(KEY_ENTER)
	await _frames(40)
	var config: Object = editor.get("config")
	_check("Frisur gewählt", config.get("parts")["frisur"] != "glatze", before)
	_check("Fokus bleibt in der Liste", root.gui_get_focus_owner() != null, _focus_text())
	var old := JSON.stringify(config.call("to_dict"))
	await _click_node(_button("ZUFALL"))
	await _frames(60)
	var now := JSON.stringify(editor.get("config").call("to_dict"))
	_check("Zufall ändert die Figur", now != old)
	await _shot_always("editor_zufall")


func _in_world() -> void:
	var client := current_scene.get_node("GameClient")
	var welcomed := func() -> bool: return client.get("state").get("welcomed")
	_check("willkommen", await _until(welcomed))
	_check("Server hat den Namen", client.get("state").get("name") == "Mira Neon")


func _editor() -> Control:
	var found := root.find_child("AvatarEditor", true, false) as Control
	return found if found != null and not found.is_queued_for_deletion() else null


func _focus_text() -> String:
	var focus := root.gui_get_focus_owner()
	return "" if focus == null or not focus is Button else (focus as Button).text


func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame
	await _frames(5)


func _enter_world(label: String) -> bool:
	var ok := await _wait_world(true)
	var from := Time.get_ticks_msec()
	while root.has_node("WorldLoadScreen"):
		if Time.get_ticks_msec() - from > 30000:
			break
		await process_frame
	await _frames(30)
	_check(label, ok)
	return ok


func _until(done: Callable, frames: int = 900) -> bool:
	for i: int in frames:
		if done.call():
			return true
		await process_frame
	return false


func _shot_always(name: String) -> void:
	await _frames(6)
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/g2_%s.png" % name)
