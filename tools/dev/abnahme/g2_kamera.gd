extends "res://tools/dev/ui/ui_e2e.gd"
## Abnahme G2.7 im Fenster: Kamera zu Fuß mit Maus, Stick und Rad, Laufen relativ zur
## Kamera, Wandabstand, freier Zeiger im Menü. Bilder `.gyro_tmp/shots/g27_*.png`.
##   godot --path . --audio-driver Dummy --resolution 1280x800 --script tools/dev/abnahme/g2_kamera.gd


func _menue() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	await _click_node(_button("Neues Spiel"))
	await _through_editor()
	await _key(KEY_ENTER)
	if not await _wait_world(true):
		_check("Welt", false)
		return
	while root.has_node("WorldLoadScreen"):
		await process_frame
	_check("Start im Auto", current_scene.get_node("DriveController").get("car") != null)
	var before := _car_pos()
	await _drive_a_bit()
	_check("Auto fährt", _car_pos().distance_to(before) > 1.0)
	await _shot_always("auto")
	await _key(KEY_E)
	await _frames(60)
	var figure: Node3D = current_scene.get_node("PlayerModeSwitch").get("avatar")
	_check("zu Fuß", figure != null)
	_check("Zeiger gefangen", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	await _shot_always("hinten")
	await _mouse_look(figure)
	await _stick(figure)
	await _zoom(figure)
	await _wall(figure)
	await _menu_frees_mouse()


func _mouse_look(figure: Node3D) -> void:
	var cam: Object = figure.get("camera")
	var yaw: float = cam.get("yaw")
	var body_yaw: float = figure.get("yaw")
	await _mouse(Vector2(450.0, 0.0))
	_check("Maus dreht die Kamera", absf(angle_difference(yaw, cam.get("yaw"))) > 0.8)
	_check("Figur bleibt stehen", is_equal_approx(body_yaw, figure.get("yaw")))
	await _shot_always("seite")
	await _mouse(Vector2(0.0, 3000.0))
	_check("unten begrenzt", is_equal_approx(cam.get("pitch"), -PI / 3.0))
	await _shot_always("von_oben")
	await _mouse(Vector2(0.0, -3000.0))
	_check("oben begrenzt", is_equal_approx(cam.get("pitch"), PI * 2.0 / 9.0))
	await _shot_always("von_unten")
	await _mouse(Vector2(0.0, 175.0))
	var start := figure.position
	var ahead := Vector2(sin(cam.get("yaw")), cos(cam.get("yaw")))
	await _hold(&"move_forward", 60)
	var way := Vector2(figure.position.x - start.x, figure.position.z - start.z)
	_check("W läuft in Blickrichtung", way.length() > 0.5 and way.normalized().dot(ahead) > 0.9)
	_check(
		"Figur dreht in Laufrichtung",
		absf(angle_difference(figure.get("yaw"), cam.get("yaw"))) < 0.2
	)


func _stick(figure: Node3D) -> void:
	var cam: Object = figure.get("camera")
	var yaw: float = cam.get("yaw")
	await _axis(JOY_AXIS_RIGHT_X, 1.0)
	await _frames(30)
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	_check("rechter Stick dreht", absf(angle_difference(yaw, cam.get("yaw"))) > 0.5)
	var start := figure.position
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	await _frames(60)
	await _shot_always("quer_laufen")
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	_check("linker Stick läuft", figure.position.distance_to(start) > 0.5)


func _zoom(figure: Node3D) -> void:
	var cam: Object = figure.get("camera")
	await _wheel(MOUSE_BUTTON_WHEEL_UP, 20)
	_check("Rad: nah", is_equal_approx(cam.get("distance"), 2.0), str(cam.get("distance")))
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN, 30)
	_check("Rad: fern", is_equal_approx(cam.get("distance"), 8.0))
	await _wheel(MOUSE_BUTTON_WHEEL_UP, 7)


## Rücken zur nächsten Hauswand: die Kamera rückt näher statt hindurchzusehen.
func _wall(figure: Node3D) -> void:
	var lots: Array = figure.get("lots")
	var at := Vector2(figure.position.x, figure.position.z)
	var best: Rect2 = lots[0]
	for lot: Rect2 in lots:
		if lot.get_center().distance_squared_to(at) < best.get_center().distance_squared_to(at):
			best = lot
	var spot := Vector2(best.end.x + 1.0, best.get_center().y)
	figure.call("place", spot, PI / 2.0)
	await _frames(60)
	var cam: Camera3D = figure.get("camera")
	var inside := best.has_point(Vector2(cam.global_position.x, cam.global_position.z))
	var gap := cam.global_position.distance_to(figure.position + Vector3(0.0, 1.4, 0.0))
	_check("Kamera vor der Wand", not inside and gap < 1.5, "%s %.2f" % [inside, gap])
	await _shot_always("wand")


func _menu_frees_mouse() -> void:
	for i: int in 3:
		await _key(KEY_ESCAPE)
		await _frames(10)
		if _button("Weiter") != null:
			break
	_check("Zeiger frei im Menü", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)


func _mouse(relative: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = relative
	e.screen_relative = relative
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _frames(20)


func _wheel(button: MouseButton, times: int) -> void:
	for i: int in times:
		for down: bool in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = button
			e.pressed = down
			e.position = Vector2(640.0, 400.0)
			Input.parse_input_event(e)
			Input.flush_buffered_events()
			await process_frame
	await _frames(20)


func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame


func _hold(action: StringName, frames: int) -> void:
	Input.action_press(action)
	await _frames(frames)
	Input.action_release(action)
	await _frames(10)


func _shot_always(name: String) -> void:
	await _frames(6)
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/g27_%s.png" % name)
