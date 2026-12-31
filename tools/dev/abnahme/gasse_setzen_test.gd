extends "res://tools/dev/abnahme/werkzeug_eingabe_test.gd"
## Map editor with real input: a pedestrian zone is drawn, a gate stands across it, a house is
## refused there, and undo takes both back.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/gasse_setzen_test.gd
## Output as in werkzeug_eingabe_test.gd. Untyped (--script).

const ZONE := "PEDESTRIAN"
const GATE := "chinatown/paifang"
const HOUSE := "chinatown/teehaus"


func _run() -> void:
	await frames(200)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	bm = current_scene.get_node("BuildMode")
	dock = bm.dock
	map = bm.map
	input = bm.input_handler
	TestKarte.setup(bm, "gasse_setzen")
	while not bm.roads.store.is_ready():
		await process_frame
	bm.houses.blocks.poll(true)
	spot = _free_spot()
	check("freie Stelle", spot != Vector2.INF, str(spot))
	await _street()
	await _place(GATE, spot, true)
	await _place(HOUSE, spot + Vector2(20, 0), false)
	await aim(spot + Vector2(-20, 0), 45.0)
	await frames(60)
	await shot("gasse")
	await _tidy("gasse")
	TestKarte.cleanup()
	print("WERKZEUG ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _street() -> void:
	await choose("street")
	bm.roads.bar.select_class(ZONE)
	await click(spot + Vector2(-40, 0))
	await click(spot + Vector2(40, 0))
	await idle()
	await key(KEY_ENTER)
	check("Gasse gezeichnet", str(map.segments[-1].get("class", "")) == ZONE, map.segments[-1])
	bm.houses.actions.bands_near(spot, 60.0, true)


## Chooses [param model] and clicks at [param at] with the free placement of the editor.
func _place(model: String, at: Vector2, fits: bool) -> void:
	var name := model.get_file()
	await choose("house")
	bm.houses.bar.select_key(model)
	bm.houses.house.turn = 90.0
	var before: int = map.buildings_placed.size()
	var p := await aim(at)
	var down := InputEventKey.new()
	down.keycode = KEY_ALT
	down.physical_keycode = KEY_ALT
	down.pressed = true
	Input.parse_input_event(down)
	await _free_click(p)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await idle()
	var at_mouse := bm.houses.house.get("_pos") as Vector2
	check("%s: auf der Gasse" % name, at_mouse.distance_to(at) < 2.0, at_mouse)
	check("%s: frei gesetzt" % name, bm.houses.house.get("_free") == true)
	var grown: int = map.buildings_placed.size() - before
	check("%s: %s" % [name, "steht" if fits else "abgelehnt"], grown == int(fits), grown)


func _free_click(p: Vector2) -> void:
	var move_event := InputEventMouseMotion.new()
	move_event.alt_pressed = true
	_mouse(move_event, p)
	await frames(2)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.alt_pressed = true
		_mouse(e, p)
		await frames(2)
