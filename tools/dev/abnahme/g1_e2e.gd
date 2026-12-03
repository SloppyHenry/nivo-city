extends "res://tools/dev/ui/ui_e2e.gd"
## Abnahme G1 im Fenster: HUD-Zeile, Testbuchung (F7), Schnellspeichern und -laden (F5/F9),
## keine abgelehnte Bewegung beim Fahren und Laufen. Bild `.gyro_tmp/shots/g1_hud_zeile.png`.
##   godot --path . --audio-driver Dummy --resolution 1280x720 --script tools/dev/abnahme/g1_e2e.gd

var _rejected: Array[String] = []
var _booked_at := -1


func _menue() -> void:
	await _click_node(_button("Neues Spiel"))
	await _through_editor()
	await _key(KEY_ENTER)
	var ok := await _wait_world(true)
	_check("Welt im Spielmodus", ok)
	if not ok:
		return
	var line := _line()
	_check("HUD-Zeile sichtbar", line.visible and line.text.ends_with("200 CR"), line.text)
	_listen()
	await _drive_a_bit()
	await _booking()
	await _walk_a_bit()
	await _save_and_load()


## Tasten kommen erst an, wenn auch der Ladebildschirm weg ist (er prüft die Bildrate bis 8 s).
func _wait_world(want_play: bool) -> bool:
	if not await super(want_play):
		return false
	var from := Time.get_ticks_msec()
	while WorldLoadScreen.is_active() and Time.get_ticks_msec() - from < 30000:
		await process_frame
	print("UI MESSUNG Ladebildschirm danach noch ms: ", Time.get_ticks_msec() - from)
	await _frames(10)
	return not WorldLoadScreen.is_active()


func _line() -> Label:
	return current_scene.get_node("Hud/StatusLine")


## Ablehnungen und den Frame der ersten Anzeige von 210 CR mitschreiben.
func _listen() -> void:
	var client := current_scene.get_node("GameClient")
	client.connect("rejected", func(_c: String, text: String) -> void: _rejected.append(text))
	client.connect(
		"state_changed",
		func(state: RefCounted) -> void:
			if _booked_at < 0 and int(state.get("cash")) == 210:
				_booked_at = Engine.get_process_frames()
	)


func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func _booking() -> void:
	var sent := Engine.get_process_frames()
	_press(KEY_F7)
	_check("Testbuchung nicht sofort", _line().text.ends_with("200 CR"), _line().text)
	await _frames(10)
	print("UI MESSUNG Testbuchung: Frames von Anfrage bis Antwort: ", _booked_at - sent)
	_check("Testbuchung angezeigt", _line().text.ends_with("210 CR"), _line().text)
	_check("Antwort nach 2 Frames", _booked_at - sent == 2, str(_booked_at - sent))
	await _shot_always("hud_zeile")


## Aussteigen, gehen und rennen, wieder in den Vogel.
func _walk_a_bit() -> void:
	await _key(KEY_E)
	await _frames(30)
	_check("zu Fuß", str(current_scene.get_node("PlayerModeSwitch").get("mode")) == "1")
	Input.action_press(&"move_forward")
	await _frames(90)
	Input.action_press(&"avatar_run")
	await _frames(90)
	await _shot_always("hud_zu_fuss")
	Input.action_release(&"move_forward")
	Input.action_release(&"avatar_run")
	await _frames(10)
	_check("keine abgelehnte Bewegung", _rejected.is_empty(), str(_rejected.slice(0, 5)))


func _save_and_load() -> void:
	await _key(KEY_F5)
	var saved := SaveGame.read("schnell")
	_check("F5: 210 CR gespeichert", not saved.is_empty() and int(saved["geld"]["bar"]) == 210)
	if saved.is_empty():
		return
	var from := float(saved["uhr"]["sekunden"])
	await _key(KEY_F7)
	await _frames(240)
	_check("danach 220 CR", _line().text.ends_with("220 CR"), _line().text)
	var running := float(_server()["uhr"]["sekunden"])
	var old := current_scene.get_instance_id()
	await _key(KEY_F9)
	var ok := await _wait_new_world(old)
	_check("F9: Welt neu geladen", ok)
	if not ok:
		return
	var seconds := float(_server()["uhr"]["sekunden"])
	_check("F9: Geld behalten", int(_server()["geld"]["bar"]) == 210, str(_server()["geld"]))
	_check("F9: Anzeige 210 CR", _line().text.ends_with("210 CR"), _line().text)
	var info := "geladen %.1f, gespeichert %.1f, vor F9 %.1f" % [seconds, from, running]
	print("UI MESSUNG Uhr: ", info, " · Anzeige „", _line().text, "“")
	_check("F9: Uhr behalten", seconds >= from and seconds < running, info)
	await _shot_always("hud_geladen")


## Wartet nach F9, bis eine neue Welt im Spielmodus steht.
func _wait_new_world(old: int) -> bool:
	for i: int in 900:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != old:
			return await _wait_world(true)
	return false


func _shot_always(name: String) -> void:
	await _frames(6)
	DirAccess.make_dir_recursive_absolute("res://.gyro_tmp/shots")
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/g1_%s.png" % name)
