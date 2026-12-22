extends SceneTree
## Water tool in the Steam Deck profile with the gamepad only (run with SteamDeck=1, like
## b6_pad_test): RB to the tool "Wasser", D-pad down into the bar, D-pad to the kind "Kai",
## A takes it, B back to the map, A sets points with the pad cursor, D-pad into the bar and
## A on "Fertig" builds the quay. Window:
##   SteamDeck=1 godot --path . --script tools/dev/abnahme/wasserbau_pad_test.gd
## Output "WASSERBAU PAD ok|FEHLER <Name>", final "WASSERBAU PAD ERGEBNIS n/m". Untyped.

var _bm: Node = null
var _dock: Node = null
var _ok := 0
var _total := 0
var _device := 0


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _frames(320)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	_dock = _bm.get("dock")
	TestKarte.setup(_bm, "wasserbau_pad")
	var scale: float = _dock.get("ui_scale")
	_check("Deck-Profil aktiv", scale > 1.0, "ui_scale %.2f" % scale)
	_dock.call("set_tool", &"select")
	for i: int in 12:
		if str(_dock.call("current_tool")) == "water":
			break
		await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check("RB erreicht Wasser", str(_dock.call("current_tool")) == "water")
	if str(_dock.call("current_tool")) != "water":
		_finish()  # without the water tool the rest has nothing to work on
		return
	var w: Object = _bm.get("input_handler").water
	var bar: Control = w.get("bar")
	_check("Leiste sichtbar", bar.is_visible_in_tree())
	var r := bar.get_global_rect()
	var vp := Vector2(_dock.get_viewport().get_visible_rect().size)
	var inside := r.position.x >= 0 and r.end.x * scale <= vp.x * scale + 1.0
	_check("Leiste passt auf den Schirm", inside, str(r))
	await _pick_kind(w, 3)
	_check("Pad wählt Art Kai", int(w.get("mode")) == 3, str(w.get("mode")))
	await _build_quay(w)
	await _frames(10)
	root.get_texture().get_image().save_png("res://.tmp/shots/wasserbau_deck_pad.png")
	_finish()


func _finish() -> void:
	TestKarte.cleanup()
	print("WASSERBAU PAD ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("WASSERBAU PAD %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _button(index: int) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = _device
		e.button_index = index
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await _frames(8)
	await _frames(12)


func _focused() -> Control:
	return _dock.get_viewport().gui_get_focus_owner()


## D-pad down into the bar, right until button [param name] has the focus, A, B out.
func _press_in_bar(name: String) -> bool:
	await _button(JOY_BUTTON_DPAD_DOWN)
	var found := false
	for i: int in 30:
		var f := _focused()
		if f != null and (f.name == name or (f is Button and name in str((f as Button).text))):
			found = true
			break
		await _button(JOY_BUTTON_DPAD_RIGHT)
	if found:
		await _button(JOY_BUTTON_A)
	await _button(JOY_BUTTON_B)
	return found


func _pick_kind(_w: Object, i: int) -> void:
	_check("Art-Knopf per Steuerkreuz erreichbar", await _press_in_bar("Art%d" % i))


## Puts the pad cursor on two points along the canal edge and presses A on each, then
## "Fertig" in the bar.
func _build_quay(w: Object) -> void:
	var pad: Object = _bm.get("b6").get("pad")
	var cam: Object = _bm.get("cam")
	var spot := _shore()
	WasserPfad.look(cam, _bm.get("terrain").field, spot, 140.0)
	await _frames(20)
	var k := Vector2(_bm.get("_sv").size) / root.get_visible_rect().size
	for dz: float in [-25.0, 25.0]:
		var y: float = _bm.get("terrain").field.height_at(spot.x, spot.y + dz)
		var p: Vector2 = cam.unproject_position(Vector3(spot.x, y, spot.y + dz)) / k
		pad.set("cursor_position", p)
		pad.get("cursor").set("position", p)
		pad.call("_emit_motion", Vector2.ZERO)
		await _frames(4)
		await _button(JOY_BUTTON_A)
	_check(
		"A setzt Punkte",
		(w.get("points") as PackedVector2Array).size() == 2,
		"%s Fokus %s" % [str(w.get("points")), str(_focused())]
	)
	var before: int = _bm.get("terrain").field.waters.works.list.size()
	_check("„Fertig“ per Steuerkreuz", await _press_in_bar("Fertig"))
	await _frames(20)
	var after: int = _bm.get("terrain").field.waters.works.list.size()
	_check("Kai per Pad gebaut", after == before + 1, str(w.get("bar").get("_status").text))


## A point on land 6 m east of the first water cell found in the middle row (canal/sea).
func _shore() -> Vector2:
	var f: Object = _bm.get("terrain").field
	var z: float = f.area().get_center().y
	for ix: int in range(f.cols - 1):
		var c: Vector2 = f.center_of(ix, f.rows / 2)
		var n: Vector2 = f.center_of(ix + 1, f.rows / 2)
		if f.is_water_at(c.x, c.y) and not f.is_water_at(n.x, n.y):
			return Vector2(n.x + 2.0, z)
	return f.area().get_center()
