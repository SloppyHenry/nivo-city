extends RefCounted
## Part of `p7_kurve.gd`: the curve tool with the gamepad only. "Kurve" is reached with D-pad
## down into the bar and D-pad right, A places points on the map, X undoes, Y redoes.

const Z := preload("res://tools/dev/abnahme/p15_zonen_pad.gd")


static func run(t: Object, base: Vector2) -> void:
	var across: Vector2 = t.get("across")
	var along := across.orthogonal()
	await t.call("tool", &"street")
	var found: bool = await _bar_text(t, "Kurve")
	t.call("check", "Pad: „Kurve“ in der Leiste", found)
	var n: int = t.call("curves")
	var pts: Array = [base, base + along * 80.0, base + along * 80.0 - across * 80.0]
	await t.call("look_at_points", pts)
	var hit := 0
	for p: Vector2 in pts:
		await _a_at(t, p)
		hit += 1 if t.call("hits", p) else 0
	t.call("check", "Pad: Cursor trifft alle Punkte", hit == 3, "%d/3" % hit)
	t.call("check", "Pad: Eckkurve", t.call("curves") == n + 1, t.call("info"))
	await Z._tap(t, JOY_BUTTON_B)
	await Z._tap(t, JOY_BUTTON_X)
	t.call("check", "Pad: X macht rückgängig", t.call("curves") == n)
	await Z._tap(t, JOY_BUTTON_Y)
	t.call("check", "Pad: Y stellt wieder her", t.call("curves") == n + 1)


## D-pad down into the bar, D-pad right until a button with [param text] has the focus, A, B.
static func _bar_text(t: Object, text: String) -> bool:
	var dock: Node = t.get("_dock")
	await Z._tap(t, JOY_BUTTON_DPAD_DOWN)
	var found := false
	for i: int in 30:
		var owner := dock.get_viewport().gui_get_focus_owner() as Button
		if owner != null and owner.text == text:
			found = true
			break
		await Z._tap(t, JOY_BUTTON_DPAD_RIGHT)
	if found:
		await Z._tap(t, JOY_BUTTON_A)
	await Z._tap(t, JOY_BUTTON_B)
	return found


## Pad cursor over ground point [param p], one cursor motion (as the stick sends it), then A.
static func _a_at(t: Object, p: Vector2) -> void:
	var pad: Object = t.get("_pad")
	var at: Vector2 = t.call("screen", p)
	pad.set("cursor_position", at)
	pad.get("cursor").set("position", at)
	pad.call("_emit_motion", Vector2.ZERO)
	Input.flush_buffered_events()
	await t.call("frames", 4)
	await Z._tap(t, JOY_BUTTON_A)
	await t.call("frames", 20)
