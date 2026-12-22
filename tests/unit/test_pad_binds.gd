extends "res://tests/test_case.gd"
## Controller button layout: swapping, back buttons, validation, prompts and the InputMap.

const A := JOY_BUTTON_A
const B := JOY_BUTTON_B
const Y := JOY_BUTTON_Y
const L4 := JOY_BUTTON_PADDLE2


func test_swap_and_swap_back() -> void:
	var swapped := PadBinds.assign({}, A, Y)
	assert_eq(swapped, {A: Y, Y: A})
	assert_eq(PadBinds.assign(swapped, A, Y), {})
	assert_eq(PadBinds.assign({}, A, A), {})


func test_chain_stays_a_permutation() -> void:
	var map := PadBinds.assign(PadBinds.assign({}, A, Y), B, A)
	assert_eq(map, {A: B, B: Y, Y: A})
	assert_eq(PadBinds.valid(map), map)
	assert_eq(PadBinds.physicals_in(map, Y), [B])


func test_back_button_copies_and_clears() -> void:
	var map := PadBinds.assign({}, L4, A)
	assert_eq(map, {L4: A})
	assert_eq(PadBinds.physicals_in(map, A), [A, L4])
	assert_eq(PadBinds.assign(map, L4, L4), {})
	# A regular button taking the job of a back button takes the job it copies.
	assert_eq(PadBinds.assign(map, Y, L4), {L4: A, A: Y, Y: A})


func test_invalid_layouts_fall_back() -> void:
	assert_eq(PadBinds.valid({A: Y}), {})
	assert_eq(PadBinds.valid({99: A}), {})
	assert_eq(PadBinds.valid({L4: JOY_BUTTON_PADDLE1}), {})
	assert_eq(PadBinds.valid("A"), {})
	assert_eq(PadBinds.valid({L4: B}), {L4: B})


func test_prompts_follow_the_layout() -> void:
	PadBinds.use({A: Y, Y: A})
	var text := "A rennen · Y einsteigen · X benutzen"
	assert_eq(
		PadGlyphs.translate(text, PadDevice.Family.XBOX), "Y rennen · A einsteigen · X benutzen"
	)
	assert_eq(
		PadGlyphs.translate(text, PadDevice.Family.PLAYSTATION),
		"Dreieck rennen · Kreuz einsteigen · Quadrat benutzen"
	)
	PadBinds.use(
		{JOY_BUTTON_DPAD_LEFT: JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_RIGHT: JOY_BUTTON_DPAD_LEFT}
	)
	assert_eq(PadGlyphs.translate("← Aufträge", PadDevice.Family.XBOX), "→ Aufträge")
	assert_eq(PadGlyphs.card_text("1 Pommes", PadDevice.Family.XBOX, {}, true), "→ Pommes")
	PadBinds.use({})
	assert_eq(PadGlyphs.translate(text, PadDevice.Family.XBOX), text)


func test_input_map_follows_the_layout() -> void:
	ControlsApplier.apply_buttons({A: Y, Y: A})
	assert_eq(_buttons(&"jump"), [Y])
	assert_eq(_buttons(&"avatar_run"), [JOY_BUTTON_LEFT_STICK])
	assert_eq(_buttons(&"toggle_drive"), [A])
	assert_eq(_buttons(&"ui_accept"), [Y])
	ControlsApplier.apply_buttons({L4: A})
	assert_eq(_buttons(&"jump"), [A, L4])
	ControlsApplier.apply_buttons({})
	assert_eq(_buttons(&"jump"), [A])
	assert_eq(_buttons(&"avatar_run"), [JOY_BUTTON_LEFT_STICK])
	assert_eq(_buttons(&"toggle_drive"), [Y])


func test_layout_is_stored() -> void:
	var controls := ControlsSettings.new()
	controls.pad_buttons = {A: Y, Y: A, L4: B}
	var cfg := ConfigFile.new()
	controls.write_to(cfg)
	var read := ControlsSettings.new()
	read.read_from(cfg)
	assert_eq(read.pad_buttons, {A: Y, Y: A, L4: B})
	assert_eq(read.duplicate_settings().pad_buttons, read.pad_buttons)
	cfg.set_value(ControlsSettings.SECTION, "pad_buttons", {A: Y})
	read.read_from(cfg)
	assert_eq(read.pad_buttons, {})
	read.pad_buttons = {A: Y, Y: A}
	read.reset()
	assert_eq(read.pad_buttons, {})


static func _buttons(action: StringName) -> Array:
	var out := []
	for event: InputEvent in InputMap.action_get_events(action):
		var button := event as InputEventJoypadButton
		if button != null:
			out.append(int(button.button_index))
	out.sort()
	return out
