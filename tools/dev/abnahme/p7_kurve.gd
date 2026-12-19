extends SceneTree
## Window test of the curve tool (package 7, untyped like p15_zonen): with the mouse a corner
## curve (start, corner, end) and a tangent continuation; then with the gamepad only ("Kurve"
## via D-pad in the bar, A on the map, X undo, Y redo). Steam Deck profile: SteamDeck=1.
##   godot --path . --script tools/dev/abnahme/p7_kurve.gd
## Output "P7K ok|FEHLER <Name>", last line "P7K ERGEBNIS n/m"; images in .tmp/shots/.

const PadPart := preload("res://tools/dev/abnahme/p7_kurve_pad.gd")
var _bm: Node = null
var _map: Object = null
var _cam: Object = null
var _dock: Node = null
var _pad: Object = null
var _ok := 0
var _total := 0
var _device := 0
var spot := Vector2.ZERO
var across := Vector2.RIGHT


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await frames(320)
	_bm = current_scene.get_node_or_null("BuildMode") if current_scene != null else null
	if _bm == null:
		check("Szene geladen", false)
		_finish()
		return
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_map = _bm.get("map")
	_cam = _bm.get("cam")
	_dock = _bm.get("dock")
	_pad = _bm.get("b6").get("pad")
	_pick_spot()
	var base := spot + across * 90.0
	_cam.call("jump_to", base, 220.0)
	await frames(40)
	await _mouse(base)
	await shot("p7_kurve_maus")
	await PadPart.run(self, base - across * 180.0)
	await shot("p7_kurve_pad")
	_finish()


func _finish() -> void:
	print("P7K ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func frames(n: int) -> void:
	for i: int in n:
		await process_frame


func check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("P7K %s %s %s" % ["ok" if cond else "FEHLER", name, info])


## Corner curve with three clicks, then one tangent arc from its end.
func _mouse(base: Vector2) -> void:
	await tool(&"street")
	await key(KEY_2, true)
	check("Umschalt+2 wählt Kurve", _mode() == 1)
	var along := across.orthogonal()
	var n := curves()
	await look_at_points([base, base + along * 80.0, base + along * 80.0 + across * 80.0])
	await click(base)
	await click(base + along * 80.0)
	await click(base + along * 80.0 + across * 80.0)
	check("Maus: Eckkurve mit trasse", curves() == n + 1, info())
	var cv0: Object = _bm.get("roads").get("tool").get("curve")
	var a0: Vector2 = cv0.get("anchor")
	var dir := Vector2.from_angle(float(cv0.get("heading")))
	var goal := a0 + dir * 60.0 + dir.orthogonal() * 25.0
	await look_at_points([a0, goal])
	await click(goal)
	check("Maus: Zeiger trifft Ziel", hits(goal), str(_bm.get("pointer").get("last_hit")))
	check("Maus: tangential weiter", curves() == n + 2, info())
	await key(KEY_ESCAPE)


## Centers the camera over [param pts], high enough that all of them lie in the middle
## of the view (never under the top bar, the tool bar or the hint line).
func look_at_points(pts: Array) -> void:
	var c := Vector2.ZERO
	for p: Vector2 in pts:
		c += p
	c /= float(pts.size())
	var size := root.get_visible_rect().size
	var free := Rect2(size * Vector2(0.2, 0.2), size * Vector2(0.6, 0.45))
	for h: float in [220.0, 280.0, 350.0, 450.0]:
		_cam.call("jump_to", c, h)
		await frames(20)
		var inside := true
		for p: Vector2 in pts:
			inside = inside and free.has_point(screen(p))
		if inside:
			break
	await frames(20)


## The build pointer's last ground hit is within 3 m of [param p].
func hits(p: Vector2) -> bool:
	var h: Variant = _bm.get("pointer").get("last_hit")
	return h is Vector2 and (h as Vector2).distance_to(p) < 3.0


## Segments that carry an alignment (`trasse`).
func curves() -> int:
	var n := 0
	for seg: Dictionary in _map.get("segments"):
		n += 1 if seg.has("trasse") else 0
	return n


func info() -> String:
	return str(_bm.get("roads").get("tool").get("label").get("text"))


func tool(id: StringName) -> void:
	_dock.call("set_tool", id)
	_dock.emit_signal("tool_selected", id)
	await frames(10)


## Screen point of the ground at [param p] (window coordinates).
func screen(p: Vector2) -> Vector2:
	var f: Object = _bm.get("terrain").get("field")
	var y: float = f.call("height_at", p.x, p.y) if f != null else 0.0
	var k := Vector2(_bm.get("_sv").size) / root.get_visible_rect().size
	return _cam.call("unproject_position", Vector3(p.x, y, p.y)) / k


## Injected mouse events are in window pixels; the content scale maps them to [method screen].
func click(p: Vector2) -> void:
	var at := screen(p) * Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	Input.parse_input_event(m)
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(4)


func key(code: Key, shift := false) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = pressed
		e.shift_pressed = shift
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(4)


## A straight drivable segment of 150 m or more, nearest to the map centre.
func _pick_spot() -> void:
	var nodes := {}
	for n: Dictionary in _map.get("nodes"):
		nodes[int(n["id"])] = Vector2(float(n["x"]), float(n["z"]))
	var best := INF
	for seg: Dictionary in _map.get("segments"):
		if str(seg.get("kind", "")) != "strasse" or not (seg.get("points", []) as Array).is_empty():
			continue
		var a: Vector2 = nodes.get(int(seg["a"]), Vector2.INF)
		var b: Vector2 = nodes.get(int(seg["b"]), Vector2.INF)
		if not a.is_finite() or not b.is_finite() or a.distance_to(b) < 150.0:
			continue
		var mid := (a + b) * 0.5
		if mid.length() < best:
			best = mid.length()
			spot = mid
			across = (b - a).normalized().orthogonal()


func shot(file: String) -> void:
	await frames(10)
	var tex := root.get_texture()
	var img: Image = tex.get_image() if tex != null else null
	if img == null:
		print("P7K hinweis: kein Bild (headless)")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/shots"))
	var suffix := "_deck" if OS.get_environment("SteamDeck") == "1" else ""
	img.save_png("res://.tmp/shots/%s%s.png" % [file, suffix])


func _mode() -> int:
	return int(_bm.get("roads").get("tool").get("mode"))
