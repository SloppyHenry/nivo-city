extends SceneTree
## A canal in the city dug by hand in the map editor: chooses "Hafenbecken" (Shift+5), clicks
## four corners on level ground, finishes with Enter, undoes, redoes and removes it again, and
## photographs it (.tmp/shots/stadtbecken_*). Window:
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/stadtbecken_test.gd
## Output "STADTBECKEN ok|FEHLER <Name>", last line "STADTBECKEN ERGEBNIS n/m".

const SHOTS := "res://.tmp/shots/stadtbecken_%s.png"
const SIZE := Vector2(48, 16)

var _bm: Node = null
var _ok := 0
var _total := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/shots"))
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _frames(150)
	AudioServer.set_bus_mute(0, true)
	_bm = current_scene.get_node("BuildMode")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	TestKarte.setup(_bm, "stadtbecken")
	_bm.get("dock").call("set_tool", &"water")
	_bm.get("dock").emit_signal("tool_selected", &"water")
	await _frames(4)
	await _key(KEY_5, true)
	_check("Umschalt+5 wählt Hafenbecken", int(_w().get("mode")) == BuildWater.Mode.BECKEN)
	var at := _free_spot()
	_check("freier Platz", at != Vector2.INF, str(at))
	if at != Vector2.INF:
		await _dig(at)
	TestKarte.cleanup()
	print("STADTBECKEN ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _dig(at: Vector2) -> void:
	var before := _basins()
	WasserPfad.look(_bm.get("cam"), _t().field, at, 110.0)
	await _frames(20)
	await _shot("0_vorher")
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		await _click(at + c * SIZE * 0.5)
	_check("vier Ecken", (_w().get("points") as PackedVector2Array).size() == 4)
	await _key(KEY_ENTER)
	await _idle()
	_check("Becken gebaut", _basins() == before + 1, str(_basins()))
	var slabs := root.find_child("Kaipflaster", true, false)
	_check("Pflaster am Kai", slabs != null)
	_check("Wasser im Becken", WaterQuery.at(at).depth > 1.5, str(WaterQuery.at(at).depth))
	await _shot("1_gebaut")
	_bm.call("undo")
	await _idle()
	_check("Rückgängig", _basins() == before and not WaterQuery.at(at).wet())
	_bm.call("redo")
	await _idle()
	_check("Wiederholen", _basins() == before + 1 and WaterQuery.at(at).wet())
	var hit: Dictionary = _t().field.waters.find_near(_t().field, at, 3.0)
	_check("Abriss findet es", str(hit.get("name")) == "Hafenbecken", str(hit))
	_w().call("remove_at", at, 3.0)
	await _idle()
	_check("Abriss entfernt es", _basins() == before and not WaterQuery.at(at).wet())
	await _shot("2_entfernt")


## Middle of level ground without water, streets or houses nearby.
func _free_spot() -> Vector2:
	var map: MapData = _bm.get("map")
	var f: HeightField = _t().field
	var taken: Array[Vector2] = []
	for n: Dictionary in map.nodes:
		taken.append(Vector2(n["x"], n["z"]))
	var city: Node = current_scene.find_child("Buildings", true, false)
	for p: GlbPlacement in city.get("kit") + city.get("placements"):
		taken.append(Vector2(p.transform.origin.x, p.transform.origin.z))
	for z: int in range(-420, 420, 20):
		for x: int in range(-420, 420, 20):
			var at := Vector2(x, z)
			var box := Rect2(at - SIZE, SIZE * 2.0)
			var ring := PackedVector2Array(
				[box.position, Vector2(box.end.x, box.position.y), box.end]
			)
			ring.append(Vector2(box.position.x, box.end.y))
			var near := taken.any(func(p: Vector2) -> bool: return p.distance_to(at) < 45.0)
			if not near and CityBasin.is_level(f, ring, box) and not WaterQuery.at(at).wet():
				return at
	return Vector2.INF


func _basins() -> int:
	return _t().field.waters.harbours.list.size()


func _t() -> Object:
	return _bm.get("terrain")


func _w() -> Object:
	return _bm.get("input_handler").water


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _idle() -> void:
	await _frames(4)
	var n := 0
	while (_t().is_busy() or _t().view.is_busy() or _bm.get("roads").editor.is_busy()) and n < 3600:
		await process_frame
		n += 1
	await _frames(10)


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	_ok += int(cond)
	print("STADTBECKEN %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _shot(name: String) -> void:
	await _frames(12)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(SHOTS % name)


func _click(w: Vector2) -> void:
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	var y: float = _t().field.height_at(w.x, w.y)
	var p: Vector2 = _bm.get("cam").unproject_position(Vector3(w.x, y, w.y)) / k
	var mm := InputEventMouseMotion.new()
	mm.position = p
	_mouse(mm)
	await _frames(2)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		_mouse(e)
		await _frames(1)
	await _frames(2)


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _key(code: Key, shift: bool = false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.shift_pressed = shift
		root.push_input(e)
	await _frames(3)
