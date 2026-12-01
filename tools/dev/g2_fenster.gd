extends "res://tools/dev/ui_e2e.gd"
## Abnahme G2 im Fenster, nur mit Tastatur und Gamepad: Neues Spiel → Editor → Name →
## Karte → Welt. Bilder `.gyro_tmp/shots/g2_*.png`.
##   godot --path . --audio-driver Dummy --resolution 1280x720 --script tools/dev/g2_fenster.gd

const STORE := "user://avatar_e2e.json"


func _menue() -> void:
	DirAccess.remove_absolute(STORE)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	if not await _new_game():
		return
	await _in_world()
	DirAccess.remove_absolute(STORE)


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
