extends SceneTree
## Builds a subway in the map editor with real input events, checks every step and takes
## pictures (`.tmp/shots/ubahn_*.png`). Needs a window:
##   godot --path . --audio-driver Dummy --script tools/dev/start.gd -- \
##     res://tools/dev/ubahn/metro_editor_run.gd
## Output "UBAHN ok|FEHLER <Name>"; final line "UBAHN ERGEBNIS n/m".

const Maps := preload("res://tools/dev/ubahn/metro_map.gd")
const SHOTS := "res://.tmp/shots"
const HALLS: Array[Vector2] = [Vector2(-300, 0), Vector2(0, 0), Vector2(330, 90)]

var _bm: BuildMode
var _tool: BuildMetro
var _ok := 0
var _total := 0
var _held := false


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	var map := Maps.make()
	map.metro = {}
	var dir := MapStore.user_dir("ubahn_editor_probe")
	if not MapStore.save_map(map, dir):
		push_error("; ".join(MapStore.last_errors))
		quit(1)
		return
	MapSource.active_dir = dir
	MapSource.reset()
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _frames(150)
	# A window on a sleeping screen would only get one frame per second.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60
	_bm = current_scene.get_node("BuildMode") as BuildMode
	TestKarte.setup(_bm, "ubahn")
	while not _bm.roads.store.is_ready():
		await process_frame
	_tool = _bm.input_handler.metro
	_bm.cam.jump_to(Vector2(0, 40), 440.0)
	await _frames(5)
	await _stations()
	await _tracks()
	await _exits()
	await _lines()
	await _speed()
	await _demolish()
	await _ride()
	TestKarte.cleanup()
	print("UBAHN ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _stations() -> void:
	await _key(KEY_L)
	_check("Taste L nimmt das Werkzeug", _tool.active and _bm.dock.current_tool() == &"metro")
	_move(_screen(HALLS[0]))
	await _frames(20)
	await _shot("1_geist")
	for p: Vector2 in HALLS:
		await _click(_screen(p))
	await _frames(20)
	_check("drei Bahnhöfe", _halls().size() == 3, str(_halls().size()))
	_check("zwei Strecken", _list("strecken").size() == 2)
	_check("eine Linie über alle", _stops() == 3, str(_stops()))
	_check("vier Aufgänge", (_halls()[0]["aufgaenge"] as Array).size() == 4)
	_check("ohne Funde", _tool.session.findings.is_empty(), str(_tool.session.findings))
	_check("drei Schritte zurück möglich", _bm.history.undo_label() == "Bahnhof")
	print("UBAHN Namen %s" % [_halls().map(func(h: Dictionary) -> String: return str(h["name"]))])
	await _shot("2_strasse")
	await _click(_screen(Vector2(-60, -32)))
	_check("Bahnhof im Haus abgelehnt", _halls().size() == 3)
	await _shot("3_haus")
	await _click(_screen(HALLS[1]))
	_check("Klick öffnet Eigenschaften", _bm.dock.props.visible)
	await _shot("4_eigenschaften")
	await _drag(_screen(HALLS[0]), _screen(Vector2(-250, 0)))
	_check("Bahnhof verschoben", absf(float(_halls()[0]["x"]) + 250.0) < 6.0, str(_halls()[0]["x"]))
	await _key(KEY_Z, true)
	await _frames(4)
	_check("Strg+Z", absf(float(_halls()[0]["x"]) + 300.0) < 2.0, str(_halls()[0]["x"]))


func _tracks() -> void:
	await _key(KEY_2, false, true)
	await _frames(45)
	_check("Strecke zeigt den Untergrund", _bm.terrain.view.is_underground())
	await _shot("5_untergrund")
	_move(_screen(Vector2(-150, 0), -5.95))
	await _frames(4)
	_check("Strecke unter dem Zeiger", _tool.hand.track() > 0)
	_check("Längsschnitt gefüllt", _tool.bar.section.count() > 10)
	for i: int in 6:
		await _key(KEY_PAGEDOWN)
	await _frames(20)
	_check("tiefer gelegt", _lowest() < -8.0, str(_lowest()))
	await _shot("6_tiefe")
	for i: int in 6:
		await _key(KEY_Z, true)
	await _frames(4)
	_check("Tiefe zurück", _lowest() > -6.2, str(_lowest()))
	var n := _list("strecken").size()
	_bm.cam.jump_to(Vector2(360, 40), 260.0)
	await _frames(6)
	await _click(_screen(HALLS[2], -5.95))
	_check("Strecke begonnen", _tool.hand.is_drawing())
	await _click(_screen(Vector2(440, 60), -5.95))
	_move(_screen(Vector2(450, -30), -5.95))
	await _frames(20)
	await _shot("7_zeichnen")
	await _key(KEY_ESCAPE)
	_check("Esc bricht ab", not _tool.hand.is_drawing() and _list("strecken").size() == n)
	_check("Werkzeug bleibt", _tool.active)
	_bm.cam.jump_to(Vector2(-60, 10), 110.0)
	await _frames(20)
	_check("Züge fahren unten", _tool.view.traffic.visible and _tool.view.traffic.count() > 0)
	await _shot("7b_zuege")


func _exits() -> void:
	await _key(KEY_3, false, true)
	await _frames(45)
	_check("Aufgänge zeigen die Straße", not _bm.terrain.view.is_underground())
	_bm.cam.jump_to(HALLS[1], 90.0)
	await _frames(10)
	await _shot("8_aufgaenge")
	var at := Vector2(_tool.places[8 * 4 + 2], _tool.places[8 * 4 + 4])
	var before := (_halls()[1]["aufgaenge"] as Array).size()
	await _click(_screen(at))
	_check("Aufgang zu", (_halls()[1]["aufgaenge"] as Array).size() == before - 1)
	await _click(_screen(at))
	_check("Aufgang wieder auf", (_halls()[1]["aufgaenge"] as Array).size() == before)


func _lines() -> void:
	await _key(KEY_4, false, true)
	_bm.cam.jump_to(Vector2(0, 40), 440.0)
	await _frames(10)
	await _click(_screen(HALLS[2]))
	_check("Bahnhof aus der Linie", _stops() == 2, str(_stops()))
	await _click(_screen(HALLS[2]))
	_check("Bahnhof wieder drin", _stops() == 3, str(_stops()))
	_tool.pick_line(_tool.line)
	await _frames(4)
	for kind: String in ["nachtlinie", "modern", "stadtbahn"]:
		await _press("Anderer Zug")
		_check("Knopf stellt auf " + kind, _train() == kind, _train())
		await _shot("9_linie_" + kind)
	await _key(KEY_Z, true)
	await _frames(4)
	_check("Strg+Z holt den Zug zurück", _train() == "modern", _train())
	await _shot("9_linie")


func _train() -> String:
	return str(_list("linien")[0]["zug"])


## Clicks the button [param text] of the dock where it is on the screen.
func _press(text: String) -> void:
	for b: Button in _bm.dock.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			await _click(b.get_global_transform_with_canvas() * (b.size * 0.5))
			await _frames(6)
			return
	_check("Knopf " + text, false, "nicht zu sehen")


func _speed() -> void:
	await _key(KEY_1, false, true)
	var all := PackedFloat64Array()
	for i: int in 150:
		_move(_screen(Vector2(-420.0 + i * 5.0, sin(i * 0.2) * 60.0 + 20.0)))
		await process_frame
		all.append(_tool.frame_ms)
		if _tool.frame_ms > 3.0:
			print("UBAHN langsam: Bild %d, %.1f ms" % [i, _tool.frame_ms])
	all.sort()
	var last := all.size() - 1
	var few := [all[last / 2], all[int(last * 0.95)], all[last]]
	print("UBAHN Vorschau ms: Mitte %.2f, 95 %% %.2f, max %.2f" % few)
	var once := [_tool.session.step_ms, _tool.session.ground_ms]
	print("UBAHN Schritt %.1f ms, Umgebung %.1f ms" % once)


func _demolish() -> void:
	await _key(KEY_X)
	await _key(KEY_7, false, true)
	await _frames(6)
	_check("Abriss zeigt die U-Bahn", _tool.view.visible)
	await _click(_screen(Vector2(-150, 0)))
	_check("Strecke abgerissen", _list("strecken").size() == 1)
	await _key(KEY_Z, true)
	await _frames(4)
	_check("Abriss zurück", _list("strecken").size() == 2)


func _ride() -> void:
	await _key(KEY_L)
	_tool.start_ride(HALLS[1])
	await _frames(90)
	_check("Testfahrt läuft", _bm.mode == BuildSwitch.Mode.SPIELEN)
	print("UBAHN Welt erneuert in %.1f ms" % _tool.ride.last_ms)
	var modes := current_scene.get_node("PlayerModeSwitch") as PlayerModeSwitch
	_check("zu Fuß", modes.avatar != null)
	var world := _bm.terrain.view.get_parent().get_node_or_null("UBahn") as MetroWorld
	_check("U-Bahn in der Welt", world != null and world.stations.size() == 3)
	if world != null and modes.avatar != null:
		var near := world._stairs_distance(modes.avatar.position)
		_check("vor der Treppe", near < 8.0, str(near))
	await _frames(500)
	await _shot("10_testfahrt")
	_bm.enter_build()
	await _frames(10)
	_check("wieder im Editor", _bm.mode == BuildSwitch.Mode.BAUEN)


func _list(key: String) -> Array:
	return _bm.map.metro.get(key, [])


func _halls() -> Array:
	return _list("bahnhoefe")


func _stops() -> int:
	return 0 if _list("linien").is_empty() else (_list("linien")[0]["halte"] as Array).size()


func _lowest() -> float:
	var low := 0.0
	for s: Dictionary in _list("strecken"):
		for p: Array in s["profil"]:
			low = minf(low, float(p[1]))
	return low


## Window position (virtual pixels) of a point at height [param y] above the ground.
func _screen(p: Vector2, y := 0.0) -> Vector2:
	var k := Vector2(_bm.pointer.sv.size) / root.get_visible_rect().size
	var ground := _bm.terrain.field.height_at(p.x, p.y)
	return _bm.cam.unproject_position(Vector3(p.x, ground + y, p.y)) / k


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info := "") -> void:
	_total += 1
	_ok += int(cond)
	print("UBAHN %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	if _held:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	_mouse(e)


func _button(p: Vector2, down: bool) -> void:
	_held = down
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	_mouse(e)


func _click(p: Vector2) -> void:
	_move(p)
	await _frames(3)
	_button(p, true)
	await _frames(1)
	_button(p, false)
	await _frames(3)


func _drag(from: Vector2, to: Vector2) -> void:
	_move(from)
	await _frames(3)
	_button(from, true)
	await _frames(2)
	for i: int in 10:
		_move(from.lerp(to, (i + 1) / 10.0))
		await _frames(2)
	await _frames(20)
	_button(to, false)
	await _frames(3)


func _key(code: Key, ctrl := false, shift := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		e.shift_pressed = shift
		root.push_input(e)
	await _frames(2)


func _shot(name: String) -> void:
	await _frames(3)
	root.get_texture().get_image().save_png("%s/ubahn_%s.png" % [SHOTS, name])
