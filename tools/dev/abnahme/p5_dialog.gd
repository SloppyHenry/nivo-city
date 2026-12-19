class_name P5Dialog
extends RefCounted
## Part of `p5_landschaft.gd`: the dialog "Landschaft erzeugen" in the Steam Deck profile
## (1280×800, frame scaled by 1.5) worked with the gamepad only: open from the terrain bar,
## pick a template, roll the seed, preview under a second, B closes.


static func run(r: Object) -> void:
	var dock: BuildDock = r.bm.get("dock")
	var t: BuildTerrain = r.terrain
	var dlg: LandscapeDialog = t.landscape.dialog
	var win := DisplayServer.window_get_size()
	DisplayServer.window_set_size(Vector2i(1280, 800))
	dock.ui_scale = 1.5
	dock.call("_fit")
	dock.set_tool(&"terrain")
	dock.tool_selected.emit(&"terrain")
	await r.frames(20)
	await _button(r, JOY_BUTTON_DPAD_DOWN)
	(t.bar.find_child("Generator", true, false) as Button).grab_focus()
	await r.frames(5)
	await _button(r, JOY_BUTTON_A)
	r.check("Deck: A auf „Generator“ öffnet den Dialog", dlg.visible)
	await r.frames(30)
	r.check("Deck: Dialog passt ins Bild", _fits(dlg), _edges(dlg))
	r.check(
		"Vorschau unter 1 s",
		LandscapePreview.last_ms < 1000.0,
		"%.0f ms" % LandscapePreview.last_ms
	)
	r.check("Vorschau da", dlg._picture.texture != null)
	var before := int(dlg.values["vorlage"])
	await _focus_to(r, dock, "Vorlage1")
	await _button(r, JOY_BUTTON_A)
	r.check(
		"Pad: Vorlage „Flusstal“ gewählt", int(dlg.values["vorlage"]) == 1, "vorher %d" % before
	)
	var seed := int(dlg.values["seed"])
	for i: int in 12:
		await _button(r, JOY_BUTTON_DPAD_DOWN)
	await _focus_to(r, dock, "Wuerfeln", JOY_BUTTON_DPAD_LEFT)
	await _button(r, JOY_BUTTON_A)
	r.check("Pad: Würfeln ändert den Seed", int(dlg.values["seed"]) != seed)
	await r.frames(30)
	await r.shot("dialog_deck")
	await _button(r, JOY_BUTTON_B)
	r.check("Pad: B schließt den Dialog", not dlg.visible)
	dock.ui_scale = 1.0
	DisplayServer.window_set_size(win)
	dock.call("_fit")
	await r.frames(10)


static func _fits(c: Control) -> bool:
	var vp := c.get_viewport().get_visible_rect().size
	var rect := _screen_rect(c)
	return (
		rect.position.x >= 0.0
		and rect.position.y >= 0.0
		and rect.end.x <= vp.x
		and rect.end.y <= vp.y
	)


static func _edges(c: Control) -> String:
	var rect := _screen_rect(c)
	return "%.0f,%.0f..%.0f,%.0f" % [rect.position.x, rect.position.y, rect.end.x, rect.end.y]


static func _screen_rect(c: Control) -> Rect2:
	var xf := c.get_global_transform_with_canvas()
	return Rect2(xf * Vector2.ZERO, xf.basis_xform(c.size))


## Moves the focus along [param dir] (and every sixth step down) until a button named
## [param key] has it (max 40 steps).
static func _focus_to(
	r: Object, dock: Node, key: String, dir: int = JOY_BUTTON_DPAD_RIGHT
) -> Control:
	var owner: Control = null
	for i: int in 40:
		owner = dock.get_viewport().gui_get_focus_owner()
		if owner is Button and (owner.name == key or (owner as Button).text == key):
			return owner
		await _button(r, JOY_BUTTON_DPAD_DOWN if i % 6 == 5 else dir)
	return owner


static func _button(r: Object, index: int) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = index
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await r.frames(14)
	await r.frames(10)
