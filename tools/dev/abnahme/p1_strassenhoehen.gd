extends SceneTree
## Street heights in a window: load time, grade limits on Neontal and after generating
## mountains, junction plateaus, building a raised street with Page Up, save and reload.
##   godot --path . --script tools/dev/abnahme/p1_strassenhoehen.gd [-- alt]
## "alt": old way without the Rust profile (comparison, only load and limits).
## Output "P1 ok|FEHLER <Name>", measurements "P1 MESSUNG …", last line "P1 ERGEBNIS n/m".
## Untyped (--script).

var _bm: Node = null
var _roads: Object = null
var _t: Object = null
var _map: Object = null
var _cam: Object = null
var _ok := 0
var _total := 0
var _t0 := 0
var _old := false


func _initialize() -> void:
	_old = OS.get_cmdline_user_args().has("alt")
	TerrainFollow.native_enabled = not _old
	for f: String in DirAccess.get_files_at(PlanCache.DIR):
		if f.contains(TerrainRoadCache.KIND):
			DirAccess.remove_absolute(PlanCache.DIR.path_join(f))
	_t0 = Time.get_ticks_usec()
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	_bm = current_scene.get_node("BuildMode")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	TestKarte.setup(_bm, "p1")
	_roads = _bm.get("roads")
	_t = _bm.get("terrain")
	_map = _bm.get("map")
	_cam = _bm.get("cam")
	while not _roads.store.is_ready():
		await process_frame
	await _idle()
	var ms := float(Time.get_ticks_usec() - _t0) / 1000.0
	print("P1 MESSUNG %s ladezeit_ms=%.0f plan_ms=%.1f" % [_mode(), ms, _roads.editor.t_plan])
	_measure("neontal")
	await _shot("neontal")
	await _test_generator()
	if not _old:
		await _test_lift()
	TestKarte.cleanup()
	print("P1 ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _mode() -> String:
	return "alt" if _old else "neu"


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _idle() -> void:
	var n := 0
	while (_t.is_busy() or _t.view.is_busy() or _roads.editor.is_busy()) and n < 6000:
		await process_frame
		n += 1


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("P1 %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _shot(name: String) -> void:
	await _frames(6)
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	root.get_texture().get_image().save_png("res://.tmp/shots/p1_%s_%s.png" % [_mode(), name])


## Grade violations, point count, graph build time and junction plateau of the plan.
func _measure(tag: String) -> void:
	var plan: StreetPlanData = _roads.editor.plan
	var bad := StreetGrades.plan_violations(plan, plan.max_grade)
	var pts := 0
	for r: StreetPlanData.Poly in plan.roads + plan.tracks:
		pts += r.points.size()
	var t0 := Time.get_ticks_usec()
	var graph := StreetGraph.build(plan)
	var graph_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print(
		(
			"P1 MESSUNG %s %s verletzungen=%d punkte=%d graph_ms=%.0f knotenstufe_m=%.2f"
			% [_mode(), tag, bad.size(), pts, graph_ms, P1Junctions.worst_step(graph, 8.0)]
		)
	)
	for line: String in bad.slice(0, 5):
		print("P1   ", line)
	if not _old:
		_check("%s: keine Straße über ihrem Limit" % tag, bad.is_empty(), str(bad.size()))


func _test_generator() -> void:
	_cam.call("jump_to", Vector2(450.0, 300.0), 900.0)
	await _frames(10)
	var params := {"seed": 11, "huegel": 0.8, "berge": 0.9, "taeler": 0.6}
	_t.bar.emit_signal("generate_pressed", params)
	while _t.gen.is_running():
		await process_frame
	await _idle()
	_measure("berge")
	await _shot("berge")
	var steep := P1Junctions.steepest(_roads.editor.plan)
	if steep != null:
		var mid: Vector3 = steep.points[steep.points.size() / 2]
		_cam.call("jump_to", Vector2(mid.x, mid.z), 140.0)
		await _frames(30)
		await _idle()
		await _shot("berge_hang")


## Screen position (root pixels) of ground point [param w].
func _screen(w: Vector2) -> Vector2:
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	return _cam.unproject_position(Vector3(w.x, 0.0, w.y)) / k


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	_mouse(e)


func _click(p: Vector2) -> void:
	_move(p)
	await _frames(3)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		_mouse(e)
	await _frames(3)


func _key(code: Key, times: int = 1) -> void:
	for i: int in times:
		for down: bool in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = code
			e.keycode = code
			e.pressed = down
			root.push_input(e)
		await _frames(2)


## Builds a street 120 m long with the end 4 m above the terrain, saves and reloads.
func _test_lift() -> void:
	var a: Vector2 = P1Junctions.free_spot(_roads.editor.plan, _t.field, _map.bounds)
	var b := a + Vector2(120.0, 0.0)
	_cam.call("jump_to", a.lerp(b, 0.5), 160.0)
	await _frames(20)
	_bm.get("dock").emit_signal("tool_selected", &"street")
	await _frames(3)
	await _key(KEY_1)
	var tool: RoadTool = _roads.tool
	await _click(_screen(a))
	_move(_screen(b))
	await _frames(3)
	await _key(KEY_PAGEUP, 20)
	_check("Bild auf: zu steil = ungültig", not bool(tool.current.get("valid", true)))
	await _shot("hoehe_zu_steil")
	await _key(KEY_PAGEDOWN, 16)
	_check("Höhe +4 m eingestellt", is_equal_approx(tool.lift.offset, 4.0), str(tool.lift.offset))
	_check("Vorschau gültig", bool(tool.current.get("valid", false)))
	_check("Label zeigt Höhe", tool.label.text.contains("Höhe +4 m"), tool.label.text)
	await _shot("hoehe_vorschau")
	var before: int = _map.segments.size()
	await _click(_screen(b))
	await _key(KEY_ESCAPE)
	await _idle()
	var seg := _hand_segment(_map)
	_check("Straße mit Handprofil gebaut", _map.segments.size() > before and not seg.is_empty())
	await _shot("hoehe_gebaut")
	_t.bar.emit_signal("save_pressed")
	await _frames(3)
	var back: MapData = MapStore.load_map(TestKarte.dir())
	_check("Karte geladen", back != null)
	if back == null or seg.is_empty():
		return
	var again := _hand_segment(back)
	_check("Handprofil gespeichert", not again.is_empty() and again["profil"] == seg["profil"])
	var stored := 0
	for s: Dictionary in back.segments:
		stored += 1 if s.has("profil") else 0
	print("P1 MESSUNG segmente_mit_profil=%d von %d" % [stored, back.segments.size()])
	_check("Höhen aller Straßen gespeichert", stored >= back.segments.size() * 0.9)
	var prof: Array = again["profil"]
	var end_y := float(prof[prof.size() - 1][1])
	var ground: float = maxf(_t.field.height_at(b.x, b.y), 0.0)
	_check(
		"Ende 4 m über Gelände", absf(end_y - ground - 4.0) < 0.6, "%.2f / %.2f" % [end_y, ground]
	)
	var plan := MapPlan.to_plan(back, _t.field)
	var fixed := 0
	for r: StreetPlanData.Poly in plan.roads:
		fixed += 1 if r.fixed else 0
	_check("Geladen: Profile fest", fixed >= stored - 1, str(fixed))


static func _hand_segment(m: MapData) -> Dictionary:
	for s: Dictionary in m.segments:
		if s.get("profil_hand", false) == true and s.has("profil"):
			return s
	return {}
