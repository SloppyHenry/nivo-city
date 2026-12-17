extends "res://tests/test_case.gd"
## Controller and Steam Deck: detection, button names, window keys, settings, gyro, rumble.


func test_deck_detection() -> void:
	assert_true(PadDevice.detect_deck("1", "", "", []))
	assert_true(PadDevice.detect_deck("", "Valve\n", "Jupiter\n", []))
	assert_true(PadDevice.detect_deck("", "Valve", "Galileo", []))
	assert_true(PadDevice.detect_deck("", "", "", ["Steam Deck"]))
	assert_false(PadDevice.detect_deck("", "Valve", "Index", ["Xbox Series X Controller"]))
	assert_false(PadDevice.detect_deck("0", "", "", []))


func test_family_by_name() -> void:
	assert_eq(PadDevice.family_of("PS5 Controller"), PadDevice.Family.PLAYSTATION)
	assert_eq(PadDevice.family_of("DualSense Wireless Controller"), PadDevice.Family.PLAYSTATION)
	assert_eq(PadDevice.family_of("Nintendo Switch Pro Controller"), PadDevice.Family.NINTENDO)
	assert_eq(PadDevice.family_of("Steam Deck"), PadDevice.Family.DECK)
	assert_eq(PadDevice.family_of("Xbox Series X Controller"), PadDevice.Family.XBOX)
	assert_eq(PadDevice.family_of("Steam Virtual Gamepad"), PadDevice.Family.XBOX)


func test_translate_button_names() -> void:
	var text := "RT/LT: Gas · X: Bremse · Y: aussteigen · View: Innen/Außen · L-Stick: lenken"
	assert_eq(PadGlyphs.translate(text, PadDevice.Family.XBOX), text)
	assert_eq(
		PadGlyphs.translate(text, PadDevice.Family.PLAYSTATION),
		"R2/L2: Gas · Quadrat: Bremse · Dreieck: aussteigen · Create: Innen/Außen · L-Stick: lenken"
	)
	# Nintendo swaps A/B and X/Y in one pass.
	assert_eq(
		PadGlyphs.translate("A rennen · B zurück", PadDevice.Family.NINTENDO), "B rennen · A zurück"
	)
	assert_eq(PadGlyphs.translate("LB/RB · Start", PadDevice.Family.DECK), "L1/R1 · Start")
	assert_eq(PadGlyphs.translate("Y-Achse", PadDevice.Family.PLAYSTATION), "Y-Achse")


func test_card_text_for_pad() -> void:
	var keys := {"[Enter]": "A", "[⌫]": "X"}
	var text := "1 Pommes  2 Currywurst  3 Cola  4 Mayo\n[Enter] servieren  [⌫] neu"
	assert_eq(
		PadGlyphs.card_text(text, PadDevice.Family.PLAYSTATION, keys, true),
		"← Pommes  ↑ Currywurst  → Cola  ↓ Mayo\nKreuz servieren  Quadrat neu"
	)
	var result := "Runde vorbei: 3 von 4 richtig"
	assert_eq(PadGlyphs.card_text(result, PadDevice.Family.XBOX, keys, true), result)


func test_window_keys() -> void:
	var windows: Array[Dictionary] = [
		{
			"window": null,
			"key": KEY_I,
			"open": JOY_BUTTON_DPAD_RIGHT,
			"keys": PadWindows.INVENTORY_KEYS
		},
		{
			"window": null,
			"key": KEY_J,
			"open": JOY_BUTTON_DPAD_LEFT,
			"keys": PadWindows.list_keys()
		},
	]
	assert_eq(PadHud.key_for(JOY_BUTTON_DPAD_RIGHT, {}, windows), KEY_I)
	assert_eq(PadHud.key_for(JOY_BUTTON_DPAD_UP, {}, windows), KEY_NONE)
	assert_eq(PadHud.key_for(JOY_BUTTON_B, windows[0], windows), KEY_I)
	assert_eq(PadHud.key_for(JOY_BUTTON_DPAD_RIGHT, windows[0], windows), KEY_I)
	assert_eq(PadHud.key_for(JOY_BUTTON_Y, windows[0], windows), KEY_V)
	# In a list the D-pad picks entries, so only B closes.
	assert_eq(PadHud.key_for(JOY_BUTTON_DPAD_LEFT, windows[1], windows), KEY_1)
	assert_eq(PadHud.key_for(JOY_BUTTON_B, windows[1], windows), KEY_J)
	assert_eq(PadHud.key_for(JOY_BUTTON_A, windows[1], windows), KEY_ENTER)


func test_controls_round_trip_and_clamping() -> void:
	var controls := ControlsSettings.new()
	controls.pad_deadzone = 0.9
	assert_almost_eq(controls.pad_deadzone, ControlsSettings.MAX_DEADZONE)
	controls.vibration = 0.3
	controls.gyro = true
	controls.prompts = ControlsSettings.Prompts.NINTENDO
	controls.pad_hud = ControlsSettings.HudMode.ALWAYS
	var cfg := ConfigFile.new()
	controls.write_to(cfg)
	var back := ControlsSettings.new()
	back.read_from(cfg)
	assert_almost_eq(back.vibration, 0.3)
	assert_true(back.gyro)
	assert_eq(back.prompts, ControlsSettings.Prompts.NINTENDO)
	assert_eq(back.pad_hud, ControlsSettings.HudMode.ALWAYS)
	back.reset()
	assert_eq(back.pad_hud, ControlsSettings.HudMode.AUTO)
	assert_almost_eq(back.pad_deadzone, ControlsSettings.DEFAULT_DEADZONE)


func test_bad_enum_falls_back() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "prompts", 42)
	var controls := ControlsSettings.new()
	controls.read_from(cfg)
	assert_eq(controls.prompts, ControlsSettings.Prompts.AUTO)


func test_gyro_and_rumble_math() -> void:
	assert_eq(GyroLook.amount(Vector3(0.01, -0.02, 0.0), 1.0, 1.0), Vector2.ZERO)
	var turn := GyroLook.amount(Vector3(0.0, -1.0, 0.0), 0.5, 2.0)
	assert_almost_eq(turn.x, 1.0)  # turning the pad right turns the camera right
	assert_eq(PadRumble.crash_strength(10.0, 9.8), 0.0)  # braking
	assert_almost_eq(PadRumble.crash_strength(15.0, 0.0), 1.0)
	assert_almost_eq(PadRumble.crash_strength(-6.0, 0.0), 0.4)
