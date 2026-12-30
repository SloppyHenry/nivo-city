extends "res://tools/dev/npc/lichtshow_lauf.gd"
## Sequence for [code]pult.gd[/code].

const PICTURES := "res://.tmp/shots/pult/"

var _n := 0


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PICTURES))
	AudioServer.set_bus_mute(0, true)
	if not await _boot():
		print("PULT ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_use.life.add_child(_cam)
	var world := _use.get_parent()
	var show := _use.life.get_parent().get_node("Lichtshow") as LightShow
	var play := world.get_node("Pult") as StagePlay
	for v: NightVenues.Venue in _use.venues.list:
		if _has_desk(v):
			await _desk(v, show, play, world.get_node("Saalklang") as HallSound)
	print("PULT ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _has_desk(v: NightVenues.Venue) -> bool:
	return v.stands.any(func(s: Dictionary) -> bool: return s["art"] == "dj" and s["innen"])


func _desk(v: NightVenues.Venue, show: LightShow, play: StagePlay, sound: HallSound) -> void:
	_host.server_core().clock.seconds = LATE
	_hud(true)
	_modes.avatar.camera.make_current()
	await _enter(v)
	for i: int in v.stands.size():
		if v.stands[i]["art"] == "dj":
			_put(v.spot(i) + Vector3(0.2, 0.0, 0.1), v)
	await _wait(5.0)
	_check(_use._verb == "Auflegen", v.model + ": Hinweis " + _use._verb)
	_key()
	await _wait(1.5)
	_check(play.is_open() and play.card.visible, "Pultkarte offen")
	await _picture("karte")
	await _press(KEY_5)
	_check(show.scene == "Drop", "Taste 5: " + show.scene)
	play.card._colors[1].pressed.emit()
	await _wait(1.0)
	await _picture("drop_cyan")
	_view(v)
	_cam.make_current()
	await _picture("saal_drop")
	await _press(KEY_SPACE)
	_check(show.scene == "Strobo", "Leertaste: " + show.scene)
	await _wait(4.5)
	_check(show.scene == "Drop", "Strobo endet: " + show.scene)
	await _press(KEY_B)
	_check(show.scene == "Blackout", "B: " + show.scene)
	await _picture("saal_blackout")
	await _press(KEY_B)
	await _sound(play, sound)
	play._view.make_current()
	await _picture("ton")
	await _press(KEY_R)
	await _wait(3.0)
	_check(sound._now == HallSound.USUAL, "R: Klang wieder normal")
	await _pad_run(show, play)
	await _wait(1.0)
	_check(_modes.avatar.camera.current, "Blick wieder bei der Figur")
	_check(not play.is_open() and play.link.light(v.id).is_empty(), "Automatik nach dem Weggehen")


func _sound(play: StagePlay, sound: HallSound) -> void:
	var radio: RadioPlayer = sound.radio.call()
	var end := Time.get_ticks_msec() + 20000
	while radio.house().is_empty() and Time.get_ticks_msec() < end:
		await _wait(0.5)
	_check(not radio.house().is_empty(), "Musik des Hauses läuft")
	for id: String in ["ton/bass", "ton/echo", "ton/filter"]:
		play.card._sliders[id].value = play.card._sliders[id].max_value * 0.8
		await _wait(0.3)
	play.card._sliders["ton/laut"].value = 0.5
	await _wait(2.0)
	var bus := AudioServer.get_bus_index(HallSound.BUS)
	_check(radio._player.bus == HallSound.BUS, "Musik läuft über das Pult")
	_check(absf(sound._tone.get_band_gain_db(0) - 5.0) < 0.6, "Bass angehoben")
	_check(absf(AudioServer.get_bus_volume_db(bus) + 6.0) < 0.2, "halbe Lautstärke")
	_check(AudioServer.is_bus_effect_enabled(bus, 2), "Echo an")


## The same with a gamepad; B leaves the desk.
func _pad_run(show: LightShow, play: StagePlay) -> void:
	play.card._scenes[0].pressed.emit()
	await _wait(0.8)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	_check(play.card.scene_index() == 4, "LB: Szene davor (%d)" % play.card.scene_index())
	await _pad(JOY_BUTTON_Y)
	_check(show.scene == "Blackout", "Y: " + show.scene)
	await _pad(JOY_BUTTON_Y)
	play.card._sliders["ton/bass"].grab_focus()
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	_check(play.card._sliders["ton/bass"].value == 1.0, "Steuerkreuz: Bass")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	var focus := get_viewport().gui_get_focus_owner()
	_check(focus == play.card._sliders["ton/mitten"], "Steuerkreuz: nächster Regler")
	await _pad(JOY_BUTTON_B)
	await _wait(0.8)
	_check(not _use.is_seated(), "B verlässt das Pult")


func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await _wait(0.1)
	await _wait(0.8)


func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
	await _wait(0.8)


func _picture(label: String) -> void:
	await RenderingServer.frame_post_draw
	_n += 1
	var image := get_tree().root.get_texture().get_image()
	image.save_png(PICTURES + "%02d_%s.png" % [_n, label])
