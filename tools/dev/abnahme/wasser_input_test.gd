extends SceneTree

## Water with real input: mountains, a river into the valley and a mountain lake, undo/redo,
## save, reload, pictures into .tmp/shots/. Window: godot --path . --script <this file>
## Output "WASSER ok|FEHLER <Name>"; final line "WASSER ERGEBNIS n/m". Untyped (--script).

const Spaet := preload("res://tools/dev/abnahme/spaet_klasse.gd")
const SHOTS := "res://.tmp/shots/wasser_%s.png"

var _bm: Node = null
var _ok := 0
var _total := 0
var _path: Array = []
var _lake_at := Vector2.INF


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/shots"))
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _boot()
	Spaet.of("TestKarte").setup(_bm, "wasser")
	await _generate()
	_path = Spaet.of("WasserPfad").downhill(_t().field, 140)
	_check("Hang gefunden", _path.size() >= 4, "%d Punkte" % _path.size())
	await _tool(&"water")
	_check("Gewässer-Leiste sichtbar", _w().bar.visible and _w().active)
	await _draw_river()
	await _place_lake()
	await _undo_redo()
	await _shots("")
	await _save_and_reload()
	Spaet.of("TestKarte").cleanup()
	print("WASSER ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _boot() -> void:
	for i: int in 150:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	while not _bm.get("roads").store.is_ready():
		await process_frame


func _t() -> Object:
	return _bm.get("terrain")


func _w() -> Object:
	return _bm.get("input_handler").water


func _cam() -> Object:
	return _bm.get("cam")


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("WASSER %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _click_world(w: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var p := _screen(w)
	var mm := InputEventMouseMotion.new()
	mm.position = p
	_mouse(mm)
	await _frames(2)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.position = p
		_mouse(e)
		await _frames(1)
	await _frames(2)


func _key(code: Key, ctrl: bool = false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		root.push_input(e)
	await _frames(2)


## Screen point of the terrain point [param w] (at its height).
func _screen(w: Vector2) -> Vector2:
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	var y: float = _t().field.height_at(w.x, w.y)
	return _cam().unproject_position(Vector3(w.x, y, w.y)) / k


func _idle() -> void:
	var n := 0
	while (_t().is_busy() or _t().view.is_busy() or _bm.get("roads").editor.is_busy()) and n < 3600:
		await process_frame
		n += 1


func _tool(id: StringName) -> void:
	_bm.get("dock").emit_signal("tool_selected", id)
	await _frames(3)


func _shot(name: String) -> void:
	await _idle()
	await _frames(6)
	root.get_texture().get_image().save_png(SHOTS % name)


func _generate() -> void:
	_cam().call("jump_to", Vector2(450.0, 300.0), 900.0)
	await _frames(6)
	_t().bar.emit_signal(
		"generate_pressed", {"seed": 11, "huegel": 0.8, "berge": 1.4, "taeler": 0.6}
	)
	while _t().gen.is_running():
		await process_frame
	await _idle()
	_check(
		"Gelände mit Bergen",
		_t().field.heights.to_byte_array().size() > 0 and _max_h() > 40.0,
		"%.0f m" % _max_h()
	)


func _max_h() -> float:
	return float(Array(_t().field.heights).max())


func _draw_river() -> void:
	var a: Vector2 = _path[0]
	var b: Vector2 = _path[_path.size() - 1]
	_cam().call("jump_to", (a + b) * 0.5, maxf(a.distance_to(b) * 1.3, 500.0))
	await _frames(10)
	var had: int = _t().field.waters.rivers.size()  # the generator makes rivers, too
	for i: int in _path.size():
		await _click_world(_path[i])
	await _frames(2)
	await _shot("fluss_vorschau")
	await _key(KEY_ENTER)
	var f: Object = _t().field
	_check("Fluss angelegt", f.waters.rivers.size() == had + 1)
	if f.waters.rivers.size() <= had:
		return
	var r: PackedFloat32Array = f.waters.rivers[had]
	var n := r.size() / 5
	var rising := 0
	for i: int in range(1, n):
		if r[i * 5 + 4] > r[(i - 1) * 5 + 4]:
			rising += 1
	print(
		(
			"WASSER MESSUNG fluss_punkte=%d quelle=%.1f muendung=%.1f gefaelle=%.1f anlegen_ms=%.1f"
			% [n, r[4], r[(n - 1) * 5 + 4], r[4] - r[(n - 1) * 5 + 4], _w().last_ms]
		)
	)
	_check("Spiegel fällt nur", rising == 0)
	_check("Quelle am Hang über dem Tal", r[4] - r[(n - 1) * 5 + 4] > 10.0)
	var mid := Vector2(r[(n / 2) * 5], r[(n / 2) * 5 + 1])
	_check("is_water_at im Fluss", f.is_water_at(mid.x, mid.y))
	_check("Wasserhöhe = Spiegel", absf(f.water_height_at(mid.x, mid.y) - r[(n / 2) * 5 + 4]) < 0.5)
	var bodies: int = f.waters.rivers.size() + f.waters.lakes.size()
	_check("Wasser-Mesh da", _w().view.body_count == bodies, "%d" % _w().view.body_count)
	for line: String in Spaet.of("WasserPfad").crossings(f, _bm.get("roads").editor.plan, r):
		print("WASSER KREUZUNG " + line)


func _place_lake() -> void:
	_lake_at = Spaet.of("WasserPfad").basin(_t().field, 4.0)
	if _lake_at == Vector2.INF:
		# No basin in the generated mountains: dig one with the brush like a player.
		_lake_at = Spaet.of("WasserPfad").high_flat(_t().field)
		await _dig(_lake_at)
	await _tool(&"water")
	_w().bar.select_mode(1)
	_look(_lake_at, 400.0)
	await _frames(8)
	var before: int = _t().field.waters.lakes.size()
	await _click_world(_lake_at)
	var f: Object = _t().field
	_check("Bergsee angelegt", f.waters.lakes.size() == before + 1, _w().bar._status.text)
	if f.waters.lakes.size() == before + 1:
		var l: Dictionary = f.waters.lakes[f.waters.lakes.size() - 1]
		print(
			(
				"WASSER MESSUNG see_zellen=%d pegel=%.1f anlegen_ms=%.1f"
				% [(l["zellen"] as PackedInt32Array).size(), float(l["pegel"]), _w().last_ms]
			)
		)
		_check("Bergsee liegt hoch", float(l["pegel"]) > 10.0, "%.1f" % float(l["pegel"]))
		_check("is_water_at im See", f.is_water_at(_lake_at.x, _lake_at.y))


func _dig(p: Vector2) -> void:
	await _tool(&"terrain")
	await _key(KEY_2)
	_t().brush.radius = 50.0
	_t().brush.strength = 4.0
	_cam().call("jump_to", p, 400.0)
	await _frames(8)
	for i: int in 6:
		var mm := InputEventMouseMotion.new()
		mm.position = _screen(p)
		_mouse(mm)
		await _frames(2)
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		e.position = _screen(p)
		_mouse(e)
		await _frames(3)
		e = e.duplicate()
		e.pressed = false
		_mouse(e)
		await _idle()


func _undo_redo() -> void:
	var n: int = _t().field.waters.lakes.size() + _t().field.waters.rivers.size()
	await _key(KEY_Z, true)
	await _idle()
	var after_undo: int = _t().field.waters.lakes.size() + _t().field.waters.rivers.size()
	_check("Rückgängig: Gewässer weg", after_undo == n - 1, "%d -> %d" % [n, after_undo])
	await _key(KEY_Y, true)
	await _idle()
	await _frames(3)
	_check(
		"Wiederholen: wieder da",
		_t().field.waters.lakes.size() + _t().field.waters.rivers.size() == n
	)
	_check("Ansicht folgt Rückgängig", _w().view.body_count == n)


func _look(p: Vector2, above: float) -> void:
	Spaet.of("WasserPfad").look(_cam(), _t().field, p, above)


func _shots(tag: String) -> void:
	var a: Vector2 = _path[0]
	var b: Vector2 = _path[_path.size() - 1]
	_cam().call("jump_to", (a + b) * 0.5, 1100.0)
	await _frames(10)
	await _shot("weit" + tag)
	var mid: Vector2 = _path[_path.size() / 2]
	_look(mid, 110.0)
	await _frames(10)
	await _shot("fluss_nah" + tag)
	_look(_lake_at, 220.0)
	await _frames(10)
	await _shot("see_nah" + tag)


func _save_and_reload() -> void:
	var rivers: Array = _t().field.waters.rivers.duplicate()
	var lakes: int = _t().field.waters.lakes.size()
	_t().bar.emit_signal("save_pressed")
	var back: Object = Spaet.of("MapStore").load_map(Spaet.of("TestKarte").dir())
	var g: Object = Spaet.of("TerrainCodec").decode(back.terrain) if back != null else null
	_check("Gespeichert mit gewaesser", back != null and back.terrain.has("gewaesser"))
	_check(
		"Datei: Flüsse und Seen gleich",
		g != null and g.waters.rivers.size() == rivers.size() and g.waters.lakes.size() == lakes
	)
	_bm.get("maps").session.load_into_game("testkarte")
	for i: int in 30:
		await process_frame
	await _boot()
	await _idle()
	await _frames(10)
	var f: Object = _t().field
	_check(
		"Neu geladen: Flüsse und Seen da",
		f.waters.rivers.size() == rivers.size() and f.waters.lakes.size() == lakes
	)
	_check("Neu geladen: Mesh da", _w().view.body_count == rivers.size() + lakes)
	await _shots("_geladen")
