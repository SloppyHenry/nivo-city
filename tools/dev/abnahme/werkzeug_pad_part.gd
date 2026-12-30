extends RefCounted
## Part `pad` of werkzeug_eingabe_test.gd: every tool with the gamepad only. RB through the
## rail, ↓ into the bar (modes, values, actions), A places, B always goes one step back.


static func run(t: Object) -> void:
	await _bars(t)
	await _place(t)


static func pad(t: Object, index: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = index
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await t.frames(4)


## Every tool: reach the last control of its bar with the D-pad, B leaves, B again selects.
static func _bars(t: Object) -> void:
	for entry: Array in BuildDock.TOOLS.slice(1):
		var id := str(entry[0])
		while t.tool() != id:
			await pad(t, JOY_BUTTON_RIGHT_SHOULDER)
			if t.tool() == "select":
				break
		t.check("Pad %s: RB erreicht es" % id, t.tool() == id, t.tool())
		await pad(t, JOY_BUTTON_DPAD_DOWN)
		t.check("Pad %s: ↓ in die Leiste" % id, t.dock.pad_focus == t.dock.context)
		await _walk(t, id)
		await pad(t, JOY_BUTTON_B)
		t.check("Pad %s: B verlässt die Leiste" % id, t.dock.pad_focus == null and t.tool() == id)
	await pad(t, JOY_BUTTON_B)
	t.check("Pad: B zurück zu Auswählen", t.tool() == "select", t.tool())


## Walks right through the bar; every tool button (mode, value, action) must be reached.
static func _walk(t: Object, id: String) -> void:
	var want := {}
	for b: Node in t.dock.context.slot.find_children("*", "BaseButton", true, false):
		if b.is_visible_in_tree() and not b.disabled:
			want[b] = true
	var total := want.size()
	for i: int in 110:
		want.erase(t.dock.pad_item)
		if want.is_empty():
			break
		await pad(t, JOY_BUTTON_DPAD_RIGHT)
	var left: Array = want.keys().map(func(b: Node) -> String: return "%s/%s" % [b.name, b.text])
	t.check("Pad %s: alle %d Knöpfe erreichbar" % [id, total], want.is_empty(), left)


static func _point(t: Object, w: Vector2) -> void:
	var p: Vector2 = await t.aim(w)
	t.bm.b6.pad.cursor_position = p
	t.bm.b6.pad.cursor.position = p
	var e := InputEventJoypadMotion.new()  # a nudge: the cursor sends its position on
	e.axis = JOY_AXIS_RIGHT_X
	e.axis_value = 0.3
	Input.parse_input_event(e)
	await t.frames(2)
	var stop := InputEventJoypadMotion.new()
	stop.axis = JOY_AXIS_RIGHT_X
	Input.parse_input_event(stop)
	await t.frames(2)


static func _place(t: Object) -> void:
	var c: Vector2 = t.spot
	t.dock.take_tool(&"street")
	var tool: Object = t.bm.roads.tool
	await _point(t, c + Vector2(-40, 0))
	await pad(t, JOY_BUTTON_A)
	t.check("Pad Straße: A setzt Punkt", tool.is_drawing())
	await pad(t, JOY_BUTTON_B)
	t.check("Pad Straße: B bricht ab, Werkzeug bleibt", not tool.is_drawing() and _is(t, "street"))
	t.dock.take_tool(&"green")
	await t.key(KEY_1, true)
	var n0: int = t.map.greenery_objects.size()
	await _point(t, c)
	await pad(t, JOY_BUTTON_A)
	t.check("Pad Grün: A setzt", t.map.greenery_objects.size() == n0 + 1)
	t.dock.take_tool(&"demolish")
	await t.key(KEY_1, true)  # the tool keeps the mode last used
	var o: Dictionary = t.map.greenery_objects[-1]
	await _point(t, Vector2(float(o["x"]), float(o["z"])))
	await pad(t, JOY_BUTTON_A)
	t.check("Pad Abreißen: A nimmt die Pflanze", t.map.greenery_objects.size() == n0)
	await t.shot("pad_abriss")
	await pad(t, JOY_BUTTON_X)
	t.check("Pad: X macht rückgängig", t.map.greenery_objects.size() == n0 + 1)
	await pad(t, JOY_BUTTON_B)
	t.check("Pad: B zurück zu Auswählen", _is(t, "select"), t.tool())


static func _is(t: Object, id: String) -> bool:
	return t.tool() == id
