extends RefCounted
## Street heights in a window (run by `p1_strassenhoehen.gd` once the world is loaded):
## load time, grade limits on Neontal and after generating mountains, junction plateaus,
## building a raised street with Page Up, save and reload.

var tree: SceneTree
var root: Window
var _bm: Node = null
var _roads: BuildRoads = null
var _t: BuildTerrain = null
var _map: MapData = null
var _cam: Object = null
var _ok := 0
var _total := 0
var _old := false


## Runs everything; [param t0] = start time in µs, [param old] = without the Rust profile.
func run(scene_tree: SceneTree, t0: int, old: bool) -> int:
	tree = scene_tree
	root = tree.root
	_old = old
	TerrainFollow.native_off = old
	_bm = tree.current_scene.get_node("BuildMode")
	TestKarte.setup(_bm, "p1")
	_roads = _bm.get("roads")
	_t = _bm.get("terrain")
	_map = _bm.get("map")
	_cam = _bm.get("cam")
	while not _roads.store.is_ready():
		await tree.process_frame
	await _idle()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("P1 MESSUNG %s ladezeit_ms=%.0f plan_ms=%.1f" % [_mode(), ms, _roads.editor.t_plan])
	_measure("neontal")
	await _shot("neontal")
	await _test_generator()
	if not _old:
		await _test_lift()
	TestKarte.cleanup()
	print("P1 ERGEBNIS %d/%d" % [_ok, _total])
	return 0 if _ok == _total else 1


func _mode() -> String:
	return "alt" if _old else "neu"


func _frames(n: int) -> void:
	for i: int in n:
		await tree.process_frame


func _idle() -> void:
	var n := 0
	while (_t.is_busy() or _t.view.is_busy() or _roads.editor.is_busy()) and n < 6000:
		await tree.process_frame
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
			% [_mode(), tag, bad.size(), pts, graph_ms, P1Junctions.worst_step(graph, 4.0)]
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
	var t0 := Time.get_ticks_usec()
	_t.bar.emit_signal("generate_pressed", params)
	while _t.gen.is_running():
		await tree.process_frame
	await _idle()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print(
		(
			"P1 MESSUNG %s erzeugen_bis_alles_folgt_ms=%.0f plan_mit_profil_ms=%.1f"
			% [_mode(), ms, _roads.editor.t_plan]
		)
	)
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


func _key(code: Key, times: int = 1, shift: bool = false) -> void:
	for i: int in times:
		for down: bool in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = code
			e.keycode = code
			e.pressed = down
			e.shift_pressed = shift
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
	await _key(KEY_1, 1, true)  # Shift+1: straight (plain digits choose the tool)
	_check("Umschalt+1: Gerade", int(_roads.tool.mode) == RoadTool.Mode.STRAIGHT)
	var tool: RoadTool = _roads.tool
	await _click(_screen(a))
	_move(_screen(b))
	await _frames(3)
	await _key(KEY_PAGEUP, 20)
	_check("Bild auf: zu steil = ungültig", not bool(tool.current.get("valid", true)))
	await _shot("hoehe_zu_steil")
	await _key(KEY_PAGEDOWN, 16)
	_check("Höhe +4 m eingestellt", is_equal_approx(tool.lift.offset, 4.0), str(tool.lift.offset))
	await _bar_step("+")
	_check("Leiste +: +5 m", is_equal_approx(tool.lift.offset, 5.0), _lift_label())
	await _bar_step("−")
	_check("Leiste −: +4 m", _lift_label() == "+4 m", _lift_label())
	_check("Vorschau gültig", bool(tool.current.get("valid", false)))
	_check("Label zeigt Höhe", tool.label.text.contains("Höhe +4 m"), tool.label.text)
	await _shot("hoehe_vorschau")
	_measure_preview(tool, a, b)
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
	_check("Handprofil gespeichert", not again.is_empty())
	if again.is_empty():
		return
	var stored := 0
	for s: Dictionary in back.segments:
		stored += 1 if s.has("profil") else 0
	print("P1 MESSUNG segmente_mit_profil=%d von %d" % [stored, back.segments.size()])
	_check("Höhen aller Straßen gespeichert", stored >= back.segments.size() * 0.9)
	var prof: Array = again["profil"]
	var end_y := float(prof[prof.size() - 1][1])
	var end_node := RoadEdit.node_by_id(back, int(again["b"]))
	var at := Vector2(float(end_node["x"]), float(end_node["z"]))
	var ground: float = maxf(_t.field.height_at(at.x, at.y), 0.0)
	_check(
		"Ende 4 m über Gelände", absf(end_y - ground - 4.0) < 0.6, "%.2f / %.2f" % [end_y, ground]
	)
	var plan := MapPlan.to_plan(back, _t.field)
	var fixed := 0
	for r: StreetPlanData.Poly in plan.roads + plan.tracks + plan.bridges:
		fixed += 1 if r.fixed else 0
	_check("Geladen: Profile fest", fixed == stored, "%d / %d" % [fixed, stored])


## Preview time while moving and the share of the height profile ([RoadLift.profile]).
func _measure_preview(tool: RoadTool, a: Vector2, b: Vector2) -> void:
	var d := {"line": PackedVector2Array([a, b]), "cls": "GRID"}
	tool.lift.profile(d)  # builds the search index once per plan
	var t0 := Time.get_ticks_usec()
	for i: int in 20:
		tool.lift.profile(d)
	var lift_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 20.0
	var worst := 0.0
	for i: int in 20:
		tool.motion(b + Vector2(0.0, float(i)), false, 160.0, _screen(b))
		worst = maxf(worst, tool.last_preview_ms)
	print("P1 MESSUNG vorschau_max_ms=%.2f davon_hoehe_ms=%.2f" % [worst, lift_ms])


## Presses the height button [param text] of the street bar (as the gamepad does).
func _bar_step(text: String) -> void:
	for b: Button in PadMath.focus_list(_roads.bar):
		if b.text == text:
			b.pressed.emit()
	await _frames(2)


func _lift_label() -> String:
	var lab: Label = _roads.bar.get("_lift")
	return lab.text


static func _hand_segment(m: MapData) -> Dictionary:
	for s: Dictionary in m.segments:
		if s.get("profil_hand", false) == true and s.has("profil"):
			return s
	return {}
