extends RefCounted
## Part of `b6_pad_test.gd`: the editor frame with the gamepad only. "Karte" menu (Start,
## D-pad, A, B), context bar (D-pad down, A on a card, B back), properties (B closes) and
## the overview map (L3); in the street bar a dropdown (↓ steps, A opens) and a number
## field (↑ raises). Untyped like the test.


static func run(test: Object) -> void:
	var bm: Node = test.get("_bm")
	var dock: Node = bm.get("dock")
	await _menu(test, bm, dock)
	await _context(test, bm, dock)
	await _street_bar(test, dock)
	dock.get("props").call("open", "Test", [["Art", "Probe"]], [])
	await test.call("_button", JOY_BUTTON_B)
	test.call("_check", "B schließt Eigenschaften", not dock.get("props").visible)
	await test.call("_button", JOY_BUTTON_LEFT_STICK)
	test.call("_check", "L3 zeigt Übersichtskarte", dock.get("minimap").visible)
	await test.call("_button", JOY_BUTTON_LEFT_STICK)
	test.call("_check", "L3 blendet Übersicht aus", not dock.get("minimap").visible)


## Start opens "Karte" on the first entry, D-pad down reaches "Öffnen …", A opens the map menu, B closes.
static func _menu(test: Object, bm: Node, dock: Node) -> void:
	var maps: Object = bm.get("maps")
	await test.call("_button", JOY_BUTTON_START)
	var pop: PopupMenu = dock.call("map_popup")
	test.call("_check", "Start öffnet Menü Karte", pop.visible)
	await _tap(test, JOY_BUTTON_DPAD_DOWN)
	test.call(
		"_check", "↓ wählt „Öffnen“", pop.get_focused_item() == 1, str(pop.get_focused_item())
	)
	await _tap(test, JOY_BUTTON_A)
	test.call("_check", "A auf „Öffnen“ öffnet Kartenmenü", bool(maps.get("menu").get("visible")))
	await test.call("_button", JOY_BUTTON_B)
	test.call("_check", "B schließt Kartenmenü", not bool(maps.get("menu").get("visible")))
	await test.call("_button", JOY_BUTTON_START)
	test.call("_check", "Start öffnet „Karte“ wieder beim ersten Druck", pop.visible)
	pop.hide()
	await test.call("_frames", 5)


## Gebäude: D-pad down into the cards, right, A takes the card, B back to the map.
static func _context(test: Object, bm: Node, dock: Node) -> void:
	dock.call("set_tool", &"house")
	dock.emit_signal("tool_selected", &"house")
	await test.call("_frames", 10)
	var house: Object = bm.get("houses").get("house")
	await test.call("_button", JOY_BUTTON_DPAD_DOWN)
	test.call("_check", "↓ fokussiert Kontextleiste", dock.get("pad_focus") == dock.get("context"))
	var before := str(house.get("key"))
	var owner: Control = dock.get_viewport().gui_get_focus_owner()
	for i: int in 12:
		if owner is Button and owner.get_parent().get_parent().name == "Karten":
			break
		await test.call("_button", JOY_BUTTON_DPAD_RIGHT)
		owner = dock.get_viewport().gui_get_focus_owner()
	await test.call("_button", JOY_BUTTON_DPAD_RIGHT)
	await test.call("_button", JOY_BUTTON_A)
	var after := str(house.get("key"))
	test.call("_check", "A nimmt eine Karte", after != before and not after.is_empty(), after)
	await test.call("_button", JOY_BUTTON_B)
	test.call("_check", "B verlässt die Leiste", dock.get("pad_focus") == null)
	dock.call("set_tool", &"select")
	dock.emit_signal("tool_selected", &"select")


## Street bar: "Raster" with A, the type dropdown with ↓ and A, the spacing field with ↑.
static func _street_bar(test: Object, dock: Node) -> void:
	dock.call("set_tool", &"street")
	dock.emit_signal("tool_selected", &"street")
	await test.call("_frames", 10)
	await test.call("_button", JOY_BUTTON_DPAD_DOWN)
	var curve: Button = await _to(
		test, dock, func(c: Control) -> bool: return c is Button and c.text == "Kurve"
	)
	test.call("_check", "Steuerkreuz erreicht „Kurve“", curve != null)
	await test.call("_button", JOY_BUTTON_A)
	test.call("_check", "A wählt „Kurve“", curve != null and curve.button_pressed)
	await _to(test, dock, func(c: Control) -> bool: return c is Button and c.text == "Raster")
	await test.call("_button", JOY_BUTTON_A)
	var types: OptionButton = await _to(
		test, dock, func(c: Control) -> bool: return c is OptionButton
	)
	var before := types.selected if types != null else -1
	await test.call("_button", JOY_BUTTON_DPAD_DOWN)
	test.call("_check", "↓ wechselt Straßentyp", types != null and types.selected != before)
	await test.call("_button", JOY_BUTTON_A)
	test.call("_check", "A öffnet Auswahlliste", types != null and types.get_popup().visible)
	await _tap(test, JOY_BUTTON_B)
	var plus: Control = await _to(
		test, dock, func(c: Control) -> bool: return c is Button and c.text == "+"
	)
	var spin: ToolStepper = ToolStepper.of(plus) if plus != null else null
	var v0 := spin.value if spin != null else 0.0
	await test.call("_button", JOY_BUTTON_DPAD_UP)
	test.call("_check", "↑ erhöht Zahlenfeld", spin != null and spin.value > v0)
	await test.call("_button", JOY_BUTTON_B)
	test.call("_check", "B verlässt Straßenleiste", dock.get("pad_focus") == null)
	dock.call("set_tool", &"select")
	dock.emit_signal("tool_selected", &"select")


## D-pad right until the pad stands on a control [param is_it] accepts; null if never.
static func _to(test: Object, dock: Node, is_it: Callable) -> Control:
	for i: int in 16:
		var c: Control = dock.get("pad_item")
		if c != null and is_it.call(c):
			return c
		await test.call("_button", JOY_BUTTON_DPAD_RIGHT)
	return null


## Short press like a thumb (holding a button repeats inside the popup).
static func _tap(test: Object, index: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = test.get("_device")
		e.button_index = index
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await test.call("_frames", 2)
	await test.call("_frames", 20)
