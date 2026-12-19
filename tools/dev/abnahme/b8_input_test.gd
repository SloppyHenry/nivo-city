extends SceneTree

## Send real input events for the features taken over from the browser editor
## (draw paths, move nodes, place furniture). Needs a window:
##   godot --path . --audio-driver Dummy --script tools/dev/abnahme/b8_input_test.gd
## Output "B8 INPUT ok|FEHLER <Name>"; final line "B8 INPUT ERGEBNIS n/m". Untyped (--script).

const Spaet := preload("res://tools/dev/abnahme/spaet_klasse.gd")

var _bm: Node = null
var _roads: Object = null
var _map: Object = null
var _ok := 0
var _total := 0


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _frames(150)
	_bm = current_scene.get_node("BuildMode")
	_roads = _bm.get("roads")
	_map = _bm.get("map")
	Spaet.of("TestKarte").setup(_bm, "b8")
	while not _roads.store.is_ready():
		await process_frame
	_bm.get("cam").call("jump_to", Vector2(0.0, 0.0), 120.0)
	await _frames(4)
	_bm.get("dock").emit_signal("tool_selected", &"street")
	await _frames(2)
	await _test_path()
	await _test_move()
	await _test_furniture()
	Spaet.of("TestKarte").cleanup()
	print("B8 INPUT ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _test_path() -> void:
	var types: OptionButton = _roads.bar.get("_types")
	var index := -1
	for i: int in types.item_count:
		if types.get_item_text(i).begins_with("Fußweg"):
			index = i
	_check("Fußweg in der Leiste", index >= 0)
	types.select(index)
	types.item_selected.emit(index)
	await _key(KEY_1, false, true)
	var s0: int = _map.segments.size()
	await _click(Vector2(250, 180))
	await _click(Vector2(400, 190))
	await _key(KEY_ESCAPE)
	await _wait_idle()
	_check("Weg erzeugt", _map.segments.size() > s0)
	_check("Art ist parkweg", str(_map.segments[-1]["kind"]) == "parkweg")
	await _shot("weg")


func _test_move() -> void:
	await _key(KEY_6, false, true)
	_check("Taste 6 wählt Verschieben", _roads.tool.mode == 5)
	var seg: Dictionary = _map.segments[-1]
	var id := int(seg["b"])
	var from: Vector2 = Spaet.of("RoadEdit").node_pos(_map, id)
	var cam: Camera3D = _bm.get("cam")
	var a := _screen(cam, from)
	await _click(a)
	_check("Knoten gegriffen", _roads.tool.mover.node == id)
	await _click(a, MOUSE_BUTTON_RIGHT)
	_check("Rechtsklick bricht ab", not _roads.tool.is_drawing())
	await _click(a)
	var b := a + Vector2(0.0, 60.0)
	_move(b)
	await _frames(3)
	await _shot("verschieben")
	_check("Vorschau gültig", bool(_roads.tool.current.get("valid", false)))
	await _click(b)
	await _wait_idle()
	var to: Variant = Spaet.of("RoadEdit").node_pos(_map, id)
	_check("Knoten verschoben", to != null and from.distance_to(to) > 3.0, "%s -> %s" % [from, to])
	await _key(KEY_Z, true)
	await _wait_idle()
	var back: Variant = Spaet.of("RoadEdit").node_pos(_map, id)
	_check("Strg+Z stellt Lage her", back != null and from.distance_to(back) < 0.1)
	await _key(KEY_Y, true)
	await _wait_idle()
	_roads.save()
	var map: Object = Spaet.of("MapStore").load_map(Spaet.of("TestKarte").dir())
	_check("Speichern + Laden", map != null and map.segments.size() == _map.segments.size())


## Choose a park bench, click on a street: it snaps to the sidewalk.
func _test_furniture() -> void:
	_bm.get("dock").emit_signal("tool_selected", &"green")
	await _frames(4)
	var bar: Node = _bm.get("houses").bar
	var pick: OptionButton = bar.get("_object")
	var index: int = bar.get("_objects").find("strasse/parkbank")
	_check("Parkbank wählbar", index > 0)
	pick.select(index)
	pick.item_selected.emit(index)
	var actions: Object = _bm.get("houses").actions
	var bands: Array = actions.band_cache.get_bands(true)
	var band: Object = null
	for b: Object in bands:
		var mid: Vector2 = (b.a + b.b) * 0.5
		if mid.length() < 60.0 and b.half - b.road >= 1.0 and b.a.distance_to(b.b) > 12.0:
			band = b
			break
	_check("Straße mit Gehweg gefunden", band != null)
	if band == null:
		return
	var centre: Vector2 = (band.a + band.b) * 0.5
	var side: Vector2 = (band.b - band.a).normalized().orthogonal()
	_bm.get("cam").call("jump_to", centre, 60.0)
	await _frames(6)
	var cam: Camera3D = _bm.get("cam")
	var n0: int = _map.greenery_objects.size()
	# Click on the roadway: the bench still ends up on the sidewalk.
	await _click(_screen(cam, centre + side * 1.0))
	_check("Parkbank gesetzt", _map.greenery_objects.size() == n0 + 1)
	if _map.greenery_objects.size() == n0:
		return
	var o: Dictionary = _map.greenery_objects[-1]
	var at := Vector2(float(o["x"]), float(o["z"]))
	var d: float = Geometry2D.get_closest_point_to_segment(at, band.a, band.b).distance_to(at)
	_check("am Gehweg", d >= band.road and d <= band.half, "%.2f" % d)
	await _shot("moebel")
	await _key(KEY_Z, true)
	_check("Strg+Z nimmt Bank zurück", _map.greenery_objects.size() == n0)
	await _key(KEY_Y, true)
	_roads.save()
	var map: Object = Spaet.of("MapStore").load_map(Spaet.of("TestKarte").dir())
	var kept := false
	for e: Dictionary in map.greenery_objects:
		kept = kept or e["key"] == "strasse/parkbank"
	_check("Bank gespeichert", kept)


## Root window position (virtual pixels) of a ground point.
func _screen(cam: Camera3D, w: Vector2) -> Vector2:
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	var y: float = _roads.editor.ground.height_at(w.x, w.y)
	return cam.unproject_position(Vector3(w.x, y, w.y)) / k


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("B8 INPUT %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	_mouse(e)


func _click(p: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	_move(p)
	await _frames(2)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.position = p
		_mouse(e)
	await _frames(2)


## [param shift]: sub-modes of a tool sit on Shift+digit (plain digits choose the tool).
func _key(code: Key, ctrl: bool = false, shift: bool = false) -> void:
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
	root.get_texture().get_image().save_png("res://.tmp/shots/b8_%s.png" % name)


func _wait_idle() -> void:
	var n := 0
	while _roads.editor.is_busy() and n < 600:
		await process_frame
		n += 1
