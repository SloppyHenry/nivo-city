extends RefCounted
## Part of `p15_zonen.gd`: zone, place and second start with the gamepad only. The cursor is
## put over a ground point (like b6_pad_test), A clicks; D-pad down enters the tool bar, D-pad
## right walks to a button, A presses it, B leaves. Untyped like the test.


static func run(t: Object) -> void:
	var bm: Node = t.get("_bm")
	var map: Object = bm.get("map")
	var dock: Node = bm.get("dock")
	var spot: Vector2 = t.get("spot")
	var across: Vector2 = t.get("across")
	await t.call("tool", &"zones")
	var before: int = (map.get("zones") as Array).size()
	for p: Vector2 in t.call("square", -150.0, 60.0):
		await _a_at(t, p)
	var drawn: int = t.get("_areas").get("zones").get("draft").size()
	t.call("check", "Pad: A setzt Zonenpunkte", drawn == 4, str(drawn))
	var pressed: bool = await _bar_button(t, dock, "Fertig")
	t.call("check", "Pad: A auf „Fertig“", pressed)
	t.call("check", "Pad zeichnet Zone", (map.get("zones") as Array).size() == before + 1)
	await t.call("tool", &"places")
	var places: int = (map.get("places") as Array).size()
	await _a_at(t, spot - across * 120.0)
	t.call("check", "Pad setzt Ort", (map.get("places") as Array).size() == places + 1)
	await t.call("tool", &"start")
	var starts: int = (map.get("starts") as Array).size()
	pressed = await _bar_button(t, dock, "WeitererStart")
	t.call("check", "Pad: A auf „Weiterer Start“", pressed)
	await _a_at(t, spot - across.orthogonal() * 60.0)
	var now: int = (map.get("starts") as Array).size()
	t.call("check", "Pad setzt weiteren Start", now == starts + 1, "%d → %d" % [starts, now])
	await t.call("tool", &"zones")  # the picture shows zones, places and starts with the bar


## Puts the pad cursor over ground point [param p] and presses A.
static func _a_at(t: Object, p: Vector2) -> void:
	var pad: Object = t.get("_pad")
	var at: Vector2 = t.call("screen", p)
	pad.set("cursor_position", at)
	pad.get("cursor").set("position", at)
	await _tap(t, JOY_BUTTON_A)


## D-pad down into the bar, D-pad right until [param name] has the focus, A, then B.
static func _bar_button(t: Object, dock: Node, name: String) -> bool:
	await _tap(t, JOY_BUTTON_DPAD_DOWN)
	var found := false
	for i: int in 40:
		var owner: Control = dock.get_viewport().gui_get_focus_owner()
		if owner != null and owner.name == name:
			found = true
			break
		await _tap(t, JOY_BUTTON_DPAD_RIGHT)
	if found:
		await _tap(t, JOY_BUTTON_A)
	await _tap(t, JOY_BUTTON_B)
	return found


static func _tap(t: Object, index: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = int(t.get("_device"))
		e.button_index = index
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await t.call("frames", 8)
