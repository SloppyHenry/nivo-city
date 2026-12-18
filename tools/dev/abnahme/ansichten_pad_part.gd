extends RefCounted
## Part of `ansichten_test.gd`: the views with the gamepad only: Start → "Karte" →
## "Ansicht …" → next view, legend inside the window, then a brush stroke held with A
## changes the overlay. Started with SteamDeck=1 (and --resolution 1280x800) it runs in the
## Steam Deck profile, as the other pad runs do; the window is not resized here.
## Untyped like the other window runs; no class names (keeps the autoload chain out).


static func run(test: Object) -> void:
	var bm: Node = test.get("_bm")
	var dock: Node = bm.get("dock")
	var v: Object = test.get("_v")
	var deck: bool = float(dock.get("ui_scale")) > 1.0
	var tag := "Deck-Pad" if deck else "Pad"
	print("AN Pad-Teil, Deck-Profil=%s Fenster %s" % [deck, DisplayServer.window_get_size()])
	await test.call("_use", 1)
	await test.call("_frames", 20)
	await _button(test, JOY_BUTTON_START)
	var pop: PopupMenu = dock.call("map_popup")
	test.call("_check", tag + ": Start öffnet „Karte“", pop.visible)
	var at := pop.item_count - 1  # "Ansicht …" is the last entry
	for i: int in at:
		await _button(test, JOY_BUTTON_DPAD_DOWN)
	test.call(
		"_check",
		tag + ": „Ansicht …“ fokussiert",
		pop.get_focused_item() == at,
		str(pop.get_focused_item())
	)
	await _button(test, JOY_BUTTON_A)
	await test.call("_frames", 6)
	var views: PopupMenu = v.get("panel").get("menu").get_popup()
	test.call("_check", tag + ": Ansichten-Menü offen", views.visible)
	await _button(test, JOY_BUTTON_DPAD_DOWN)
	await _button(test, JOY_BUTTON_A)
	await test.call("_frames", 6)
	test.call("_check", tag + ": A wählt Steigung", int(v.get("view")) == 2, str(v.get("view")))
	var legend: Control = v.get("panel").get("legend")
	test.call("_check", tag + ": Legende im Fenster", _inside(legend), str(_rect(legend)))
	await test.call("_shot", ("deck_" if deck else "pad_") + "steigung")
	await _stroke(test, bm, dock, v, tag, deck)
	await test.call("_use", 0)
	await test.call("_frames", 10)


## Gelände with RB, A held at the pad cursor (screen center) raises the ground.
static func _stroke(test: Object, bm: Node, dock: Node, v: Object, tag: String, deck: bool) -> void:
	for i: int in 12:
		if dock.call("current_tool") == &"terrain":
			break
		await _button(test, JOY_BUTTON_RIGHT_SHOULDER)
	test.call("_check", tag + ": RB wählt Gelände", dock.call("current_tool") == &"terrain")
	var t: Object = bm.get("terrain")
	bm.get("cam").call("jump_to", test.get("_spot"), 420.0)
	await test.call("_frames", 20)
	t.brush.mode = 0
	t.brush.radius = 60.0
	t.brush.strength = 3.0
	var before: Image = test.root.get_texture().get_image()
	var raster: Image = v.get("layer").call("raster")
	var data: PackedByteArray = raster.get_data()
	_press(JOY_BUTTON_A, true)
	await test.call("_frames", 90)
	_press(JOY_BUTTON_A, false)
	await test.call("_idle")
	await test.call("_frames", 12)
	var diff: float = test.call("_diff", before, test.root.get_texture().get_image())
	var changed: bool = v.get("layer").call("raster").get_data() != data
	print("AN MESSUNG pad_strich bilddiff=%.4f flicken=%s" % [diff, v.get("last_patch")])
	test.call(
		"_check",
		tag + ": Strich mit A ändert die Steigungsansicht",
		changed and diff > 0.002,
		"%.4f" % diff
	)
	await test.call("_shot", ("deck_" if deck else "pad_") + "strich")
	dock.emit_signal("tool_selected", &"select")


static func _rect(c: Control) -> Rect2:
	var xf := c.get_global_transform_with_canvas()
	return Rect2(xf * Vector2.ZERO, xf.basis_xform(c.size))


static func _inside(c: Control) -> bool:
	var r := _rect(c)
	return Rect2(Vector2.ZERO, c.get_viewport().get_visible_rect().size).encloses(r)


static func _press(index: int, pressed: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = index
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()


static func _button(test: Object, index: int) -> void:
	for pressed: bool in [true, false]:
		_press(index, pressed)
		await test.call("_frames", 8)
	await test.call("_frames", 6)
