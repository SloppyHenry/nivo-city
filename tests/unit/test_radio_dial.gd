extends "res://tests/test_case.gd"
## Radio dial: keys and pad tune the station in the car and at home, and only there.

var _tuned: Array[String] = []


func _dial(place: String) -> RadioDial:
	_tuned.clear()
	var first := str((MusicRules.catalog()["sender"] as Array)[0]["id"])
	var dial := RadioDial.new()
	dial._ready()  # the test runner has no running tree
	dial.tune.connect(func(station: String) -> void: _tuned.append(station))
	dial.show_music({"ort": place, "modus": "radio", "sender": first})
	return dial


func _key(code: Key) -> InputEventKey:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.pressed = true
	return key


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var pad := InputEventJoypadButton.new()
	pad.button_index = button
	pad.pressed = true
	return pad


func _settle(dial: RadioDial) -> void:
	dial._process(RadioDial.SETTLE_SECONDS + 0.1)


func test_period_tunes_the_next_station_in_the_car() -> void:
	if not MusicRules.available():
		return
	var dial := _dial("fahrzeug")
	dial.turn(_key(KEY_PERIOD))
	_settle(dial)
	assert_eq(_tuned.size(), 1, "one wish after the wheel rests")
	dial.free()


func test_comma_tunes_the_previous_station_at_home() -> void:
	if not MusicRules.available():
		return
	var dial := _dial("wohnung")
	dial.turn(_key(KEY_COMMA))
	_settle(dial)
	assert_eq(_tuned.size(), 1)
	dial.free()


func test_pad_tunes_in_the_car() -> void:
	if not MusicRules.available():
		return
	var dial := _dial("fahrzeug")
	dial.turn(_pad(JOY_BUTTON_LEFT_SHOULDER))
	_settle(dial)
	assert_eq(_tuned.size(), 1, "the pad tunes too")
	dial.free()


func test_nothing_on_foot() -> void:
	if not MusicRules.available():
		return
	var dial := _dial("")
	dial.turn(_key(KEY_PERIOD))
	_settle(dial)
	assert_eq(_tuned.size(), 0)
	dial.free()


func test_dial_follows_a_state_before_the_server_answers() -> void:
	if not MusicRules.available():
		return
	var dial := _dial("fahrzeug")
	dial.turn(_key(KEY_PERIOD))
	var wished: String = dial._shown
	_settle(dial)
	# A state still showing the old station arrives before the answer: the wish stays.
	dial.show_music({"ort": "fahrzeug", "modus": "radio", "sender": "alt"})
	assert_eq(dial._shown, wished, "wish is not wiped by an old state")
	dial.free()


## A radio standing in the room is on: the own music is silent, the keys tune the room's radio.
func test_keys_tune_the_radio_in_the_room() -> void:
	if not MusicRules.available():
		return
	var dial := _dial("")
	var stations: Array = MusicRules.catalog()["sender"]
	var room := {"sender": str(stations[2]["id"]), "laeuft": {"titel": "X", "kuenstler": "Y"}}
	var place := "radio:" + str(stations[2]["id"])
	var music := {"ort": place, "hoerbar": false, "modus": "radio", "sender": "a"}
	music["hintergrund"] = room
	dial.show_music(music)
	dial.turn(_key(KEY_PERIOD))
	_settle(dial)
	assert_eq(_tuned, [str(stations[3]["id"])] as Array[String], "next to the room's station")
	dial.free()


## The pad has a button for it: [method RadioDial.turn] only sees actions.
func test_every_device_has_a_binding() -> void:
	var pad := InputMap.action_get_events("radio_next").filter(
		func(e: InputEvent) -> bool: return e is InputEventJoypadButton
	)
	assert_eq(pad.size(), 1, "next station on the pad")


## The wheel moves the camera; it tunes only while the dial is open from a key.
func test_wheel_tunes_only_after_a_key() -> void:
	if not MusicRules.available():
		return
	var dial := _dial("fahrzeug")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	assert_false(dial.turn(wheel), "getting in shows the dial, the wheel stays with the camera")
	dial.turn(_key(KEY_PERIOD))
	assert_true(dial.turn(wheel), "open from a key")
	dial._process(RadioDial.SHOW_SECONDS + 1.0)
	assert_false(dial.turn(wheel), "closed again")
	dial.free()
