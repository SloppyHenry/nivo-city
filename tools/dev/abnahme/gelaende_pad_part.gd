extends RefCounted
## Part of `gelaende_werkzeuge_test.gd`: the terrain bar with the gamepad only (D-pad into the
## bar, brush name while focused, A picks, − / + change the size, "Generator" opens the dialog, B
## leaves) and in the Steam Deck profile (ui_scale 1.5 at 1280×800 without overflow).
## Untyped like the other window runs.


static func run(test: Object) -> void:
	var bm: Node = test.get("_bm")
	var dock: Node = bm.get("dock")
	var t: Object = bm.get("terrain")
	var bar: Node = t.get("bar")
	await _button(test, JOY_BUTTON_DPAD_DOWN)
	test.call(
		"_check", "Pad: ↓ fokussiert Gelände-Leiste", dock.get("pad_focus") == dock.get("context")
	)
	var owner := await _focus_to(test, dock, "Modus8")
	test.call("_check", "Pad: Fokus auf „Hang“", owner != null and owner.name == "Modus8")
	var shown: String = bar.call("shown_name")
	test.call("_check", "Pad: Name des fokussierten Pinsels sichtbar", shown == "Hang", shown)
	await _button(test, JOY_BUTTON_A)
	owner = dock.get_viewport().gui_get_focus_owner()
	test.call("_check", "Pad: A wählt „Hang“", int(t.get("brush").get("mode")) == 8)
	test.call("_check", "Pad: Fokus bleibt nach A", owner != null and owner.name == "Modus8")
	var r0: float = t.get("brush").get("radius")
	owner = await _focus_to(test, dock, "+")
	await _button(test, JOY_BUTTON_A)
	var r1: float = t.get("brush").get("radius")
	test.call("_check", "Pad: + vergrößert den Pinsel", r1 > r0, "%.0f -> %.0f" % [r0, r1])
	await _focus_to(test, dock, "Generator")
	await _button(test, JOY_BUTTON_A)
	var dlg: Control = t.get("landscape").get("dialog")
	test.call("_check", "Pad: „Generator“ öffnet den Dialog", dlg.visible)
	await test.call("_shot", "pad_leiste")
	await _button(test, JOY_BUTTON_A)
	await _button(test, JOY_BUTTON_B)
	test.call("_check", "Pad: B verlässt die Leiste", dock.get("pad_focus") == null)
	await _deck(test, dock, bar)


## Steam Deck profile: 1280×800, frame scaled by 1.5; the bar and the generator dialog
## must stay inside the window.
static func _deck(test: Object, dock: Node, bar: Control) -> void:
	var win := DisplayServer.window_get_size()
	DisplayServer.window_set_size(Vector2i(1280, 800))
	dock.set("ui_scale", 1.5)
	dock.call("_fit")
	await test.call("_frames", 20)
	test.call("_check", "Deck: Leiste passt", _fits(bar), _edges(bar))
	await test.call("_shot", "deck_leiste")
	var dlg: Control = test.get("_bm").get("terrain").get("landscape").get("dialog")
	dlg.call("open")
	await test.call("_frames", 10)
	test.call("_check", "Deck: Generator-Dialog passt", _fits(dlg), _edges(dlg))
	await test.call("_shot", "deck_generator")
	dlg.call("close")
	dock.set("ui_scale", 1.0)
	DisplayServer.window_set_size(win)
	dock.call("_fit")
	await test.call("_frames", 10)


static func _fits(bar: Control) -> bool:
	var vp := bar.get_viewport().get_visible_rect().size
	var r := _screen_rect(bar)
	var full: bool = bar.size.x + 0.5 >= bar.get_combined_minimum_size().x
	return full and r.position.x >= 0.0 and r.end.x <= vp.x and r.end.y <= vp.y


static func _edges(bar: Control) -> String:
	var r := _screen_rect(bar)
	return (
		"x %.0f..%.0f von %.0f"
		% [r.position.x, r.end.x, bar.get_viewport().get_visible_rect().size.x]
	)


static func _screen_rect(bar: Control) -> Rect2:
	var xf := bar.get_global_transform_with_canvas()
	return Rect2(xf * Vector2.ZERO, xf.basis_xform(bar.size))


## Moves the focus right until a button named or labelled [param key] has it (max 30 steps).
static func _focus_to(test: Object, dock: Node, key: String) -> Control:
	var owner: Control = null
	for i: int in 30:
		owner = dock.get_viewport().gui_get_focus_owner()
		if owner is Button and (owner.name == key or owner.text == key):
			return owner
		await _button(test, JOY_BUTTON_DPAD_RIGHT)
	return owner


static func _button(test: Object, index: int) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = index
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await test.call("_frames", 14)
	await test.call("_frames", 10)
