extends SceneTree
## Water structures with real input: after generating mountains a river is drawn, then a quay,
## a shore wall, a harbour basin, a dam and a waterfall are built with the water tool (clicks,
## Shift+digit, Enter), saved, reloaded and photographed (.tmp/shots/wasserbau_*). Window:
##   godot --path . --script tools/dev/abnahme/wasserbau_test.gd
## Output "WASSERBAU ok|FEHLER <Name>", final line "WASSERBAU ERGEBNIS n/m". Untyped (--script).

const SHOTS := "res://.tmp/shots/wasserbau_%s.png"

var _bm: Node = null
var _ok := 0
var _total := 0
var _river_index := 0
var _r := PackedFloat32Array()
var _spots := {}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/shots"))
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await _boot()
	TestKarte.setup(_bm, "wasserbau")
	await _generate_and_river()
	_tool(&"water")
	await _frames(4)
	await _line(3, "kai", [_bank(0.8, -4, 1.0), _bank(0.8, 4, 1.0)])
	await _line(2, "mauer", [_bank(0.6, -4, -1.0), _bank(0.6, 4, -1.0)])
	await _basin()
	await _dam()
	await _fall()
	await _save_and_reload()
	TestKarte.cleanup()
	print("WASSERBAU ERGEBNIS %d/%d" % [_ok, _total])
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


func _works() -> Array:
	return _t().field.waters.works.list


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("WASSERBAU %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _tool(id: StringName) -> void:
	_bm.get("dock").call("set_tool", id)
	_bm.get("dock").emit_signal("tool_selected", id)


func _idle() -> void:
	var n := 0
	while (_t().is_busy() or _t().view.is_busy() or _bm.get("roads").editor.is_busy()) and n < 3600:
		await process_frame
		n += 1


func _shot(name: String, p: Vector2, above: float) -> void:
	WasserPfad.look(_bm.get("cam"), _t().field, p, above)
	await _idle()
	await _frames(12)
	root.get_texture().get_image().save_png(SHOTS % name)


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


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


func _key(code: Key, shift: bool = false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.shift_pressed = shift
		root.push_input(e)
	await _frames(3)


func _generate_and_river() -> void:
	var gen := {"seed": 11, "huegel": 0.8, "berge": 1.4, "taeler": 0.6}
	_t().bar.emit_signal("generate_pressed", gen)
	while _t().gen.is_running():
		await process_frame
	await _idle()
	var path: Array = WasserPfad.downhill(_t().field, 140)
	var rivers: int = _t().field.waters.rivers.size()
	_tool(&"water")
	await _frames(3)
	_w().set("points", PackedVector2Array(path))
	_w().call("finish")
	await _idle()
	_check("Fluss als Grundlage", _t().field.waters.rivers.size() == rivers + 1)
	_river_index = rivers
	_r = _t().field.waters.rivers[rivers]


## Point at share [param at] of the river, [param off] points further, beside the bank
## on side [param s] (±1) [param out] m beyond the water's edge.
func _bank(at: float, off: int, s: float, out: float = 3.0) -> Vector2:
	var n := _r.size() / 5
	var i := clampi(roundi(n * at) + off, 1, n - 2)
	var p := Vector2(_r[i * 5], _r[i * 5 + 1])
	var d := (
		(
			Vector2(_r[(i + 1) * 5], _r[(i + 1) * 5 + 1])
			- Vector2(_r[(i - 1) * 5], _r[(i - 1) * 5 + 1])
		)
		. normalized()
	)
	return p + Vector2(-d.y, d.x) * s * (_r[i * 5 + 2] * 0.5 + out)


func _line(kind: int, art: String, pts: Array) -> void:
	await _key(KEY_1 + kind, true)
	_check("Umschalt+%d = %s" % [kind + 1, art], int(_w().get("mode")) == kind)
	var mid: Vector2 = (pts[0] + pts[pts.size() - 1]) * 0.5
	WasserPfad.look(_bm.get("cam"), _t().field, mid, 260.0 if art == "staumauer" else 160.0)
	await _frames(8)
	var before := _works().size()
	for p: Vector2 in pts:
		await _click(p)
	print("WASSERBAU DIAG %s punkte=%d" % [art, (_w().get("points") as PackedVector2Array).size()])
	await _key(KEY_ENTER)
	await _idle()
	var ok: bool = _works().size() == before + 1 and _works()[before]["art"] == art
	_check("%s gebaut" % art, ok, str(_w().get("bar").get("_status").text))
	if ok:
		var d: Dictionary = _works()[before]
		print(
			(
				"WASSERBAU MESSUNG %s krone=%.2f pegel=%.2f ms=%.1f"
				% [art, d["krone"], d["pegel"], _w().get("last_ms")]
			)
		)
		_spots[art] = mid
		await _shot(art, mid, 70.0)


func _basin() -> void:
	var a := _bank(0.9, -3, 1.0, 1.0)
	var b := _bank(0.9, 3, 1.0, 1.0)
	var s := (b - a).normalized().rotated(-PI * 0.5)
	if _t().field.is_water_at((a + b).x * 0.5 + s.x * 10.0, (a + b).y * 0.5 + s.y * 10.0):
		s = -s
	await _line(4, "becken", [a, b, b + s * 30.0, a + s * 30.0])
	if _spots.has("becken"):
		var p: Vector2 = (a + b) * 0.5 + s * 15.0
		_check("Becken ist Wasser", _t().field.is_water_at(p.x, p.y))


func _dam() -> void:
	var n := _r.size() / 5
	var i := roundi(n * 0.35)
	var p := Vector2(_r[i * 5], _r[i * 5 + 1])
	var d := (Vector2(_r[(i + 1) * 5], _r[(i + 1) * 5 + 1]) - p).normalized()
	var side := Vector2(-d.y, d.x) * 90.0
	await _line(5, "staumauer", [p + side, p - side])
	if _spots.has("staumauer"):
		var dam: Dictionary = _works()[_works().size() - 1]
		var cells: PackedInt32Array = dam["zellen"]
		print("WASSERBAU MESSUNG stausee_zellen=%d" % cells.size())
		_check("Stausee aufgestaut", cells.size() > 10, str(cells.size()))
		await _shot("staumauer_weit", p, 320.0)


func _fall() -> void:
	await _key(KEY_7, true)
	var n := _r.size() / 5
	var i := roundi(n * 0.15)
	var p := Vector2(_r[i * 5], _r[i * 5 + 1])
	WasserPfad.look(_bm.get("cam"), _t().field, p, 160.0)
	await _frames(8)
	var falls_before: int = _w().get("view").works_view.fall_count
	await _click(p)
	await _idle()
	await _frames(4)
	var after: int = _w().get("view").works_view.fall_count
	print("WASSERBAU MESSUNG faelle_vorher=%d nachher=%d" % [falls_before, after])
	# Downstream steps may merge into the new drop, so look for a fall at the clicked point.
	var r: PackedFloat32Array = _t().field.waters.rivers[_river_index]
	var fl := WorksBuild.falls(r, float(_w().get("vals")["stufe"]))
	var here := false
	for k: int in range(0, fl.size(), 4):
		here = here or (fl[k + 3] > 0.5 and absi(int(fl[k]) - i) <= 1)
	_check("Wasserfall gesetzt", here, "%d -> %d" % [falls_before, after])
	await _shot("wasserfall", p, 60.0)
	await _shot("leiste", p, 160.0)


func _save_and_reload() -> void:
	var count := _works().size()
	var pre := MapStore.to_text(_bm.get("roads").get("_map"))
	print("WASSERBAU DIAG to_text=%d fehler=%s" % [pre.length(), str(MapStore.last_errors)])
	var tj: Dictionary = JSON.parse_string(JSON.stringify(_bm.get("roads").get("_map").terrain))
	var wb: Dictionary = tj.get("wasserbau", {})
	var no_wb := tj.duplicate()
	no_wb.erase("wasserbau")
	var no_gw := tj.duplicate()
	no_gw.erase("gewaesser")
	print(
		(
			"WASSERBAU DIAG ohne_wb=%s ohne_gw=%s stufe=%s"
			% [
				TerrainCodec.decode(no_wb) != null,
				TerrainCodec.decode(no_gw) != null,
				str(wb.get("stufe")),
			]
		)
	)
	for e: Variant in wb.get("bauwerke", []):
		var one: Dictionary = WorksCodec._work(e)
		print("WASSERBAU DIAG werk %s leer=%s %s" % [e["art"], one.is_empty(), str(e).left(300)])
	_t().bar.emit_signal("save_pressed")
	await _idle()
	await _frames(10)
	var back: Object = MapStore.load_map(TestKarte.dir())
	var mt: Dictionary = _bm.get("roads").get("_map").terrain
	print(
		(
			"WASSERBAU DIAG works=%d map.terrain=%s status=%s dir=%s back=%s fehler=%s"
			% [
				count,
				str(mt.keys()),
				str(
					(
						_bm.get("roads").bar.get("_status").text
						if _bm.get("roads").bar.get("_status")
						else ""
					)
				),
				TestKarte.dir(),
				str(back.terrain.keys() if back else "null"),
				str(MapStore.last_errors),
			]
		)
	)
	_check("gespeichert mit wasserbau", back != null and back.terrain.has("wasserbau"))
	_check(
		"Merkmal wasserbau",
		back != null and back.needs.has("wasserbau"),
		str(back.needs if back else "")
	)
	_bm.get("maps").session.load_into_game("testkarte")
	for i: int in 30:
		await process_frame
	await _boot()
	await _idle()
	await _frames(10)
	_check("neu geladen: Bauwerke da", _works().size() == count, "%d" % _works().size())
	_check("neu geladen: Ansicht", _w().get("view").works_view.work_count == count)
	if _spots.has("kai"):
		await _shot("kai_geladen", _spots["kai"], 70.0)
	var far: Vector2 = _spots.get("staumauer", _t().field.area().get_center())
	await _shot("weit_geladen", far, 700.0)
