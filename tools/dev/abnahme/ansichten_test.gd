extends SceneTree
## Editor views with real input: V switches through every view (switch-on time, picture,
## frame rate against the view off), the overlay follows a brush stroke (only the changed
## cells, except the flow view), the traffic trial run ends with colored streets; then the
## gamepad in the Steam Deck profile ([code]ansichten_pad_part.gd[/code]). Needs a window:
##   godot --path . --script tools/dev/abnahme/ansichten_test.gd
## Output "AN ok|FEHLER <Name>", "AN MESSUNG …"; final line "AN ERGEBNIS n/m".
## Pictures in .tmp/shots/an_*.png.

const PadPart := preload("res://tools/dev/abnahme/ansichten_pad_part.gd")
const SHOTS := ["aus", "hoehenlinien", "steigung", "wasserfluss", "viertel", "verkehrslast"]
## Switch-on limit in ms (traffic excluded) and allowed frame rate loss.
const ENABLE_MS := 300.0
const FPS_SHARE := 0.85

var _bm: Node = null
var _v: Object = null
var _t: Object = null
var _cam: Object = null
var _ok := 0
var _total := 0
var _spot := Vector2.ZERO
## Loaded at run time: a compile-time reference pulls in scripts that need autoloads.
var _karte: GDScript = null


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	_bm = current_scene.get_node("BuildMode")
	_karte = load("res://tools/dev/karten/test_karte.gd")
	_karte.call("setup", _bm, "an")
	_v = _bm.get("input_handler").get("views")
	_t = _bm.get("terrain")
	_cam = _bm.get("cam")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	await _frames(60)
	_spot = _free_spot()
	print(
		(
			"AN nativ=%s Feld %dx%d"
			% [ClassDB.class_exists(&"TerrainViewsNative"), _t.field.cols, _t.field.rows]
		)
	)
	_cam.call("jump_to", _spot, 700.0)
	await _frames(30)
	var base := await _fps(90)
	print("AN MESSUNG fps_aus=%.1f" % base)
	await _shot("aus")
	await _views(base)
	await _strokes()
	if not OS.get_cmdline_user_args().has("ohne_pad"):
		await PadPart.run(self)
	await _use(0)
	_karte.call("cleanup")
	print("AN ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


## V through all views: switch-on time, picture, frame rate.
func _views(base: float) -> void:
	for i: int in range(1, ViewCatalog.NAMES.size()):
		await _key(KEY_V)
		_check("V schaltet auf %s" % ViewCatalog.NAMES[i], int(_v.get("view")) == i)
		var ms: float = _v.get("enable_ms").get(i, -1.0)
		print("AN MESSUNG einschalten_%s_ms=%.1f" % [SHOTS[i], ms])
		if i == ViewCatalog.View.VERKEHR:
			await _traffic()
		else:
			_check(
				"%s an < %d ms" % [SHOTS[i], ENABLE_MS], ms >= 0.0 and ms < ENABLE_MS, "%.1f" % ms
			)
		var legend: Control = _v.get("panel").get("legend")
		_check("%s: Legende sichtbar" % SHOTS[i], legend.visible)
		await _shot(SHOTS[i])
		var fps := await _fps(90)
		print("AN MESSUNG fps_%s=%.1f" % [SHOTS[i], fps])
		_check(
			"%s: fps >= %d %% von aus" % [SHOTS[i], int(FPS_SHARE * 100)],
			fps >= base * FPS_SHARE,
			"%.1f/%.1f" % [fps, base]
		)
	await _key(KEY_V)
	_check("V nach Verkehrslast: Aus", int(_v.get("view")) == 0)
	await _key(KEY_V, true)
	_check("Umschalt+V zurück auf Verkehrslast", int(_v.get("view")) == ViewCatalog.View.VERKEHR)


func _traffic() -> void:
	var probe: Object = _v.get("probe")
	var n := 0
	var seen_progress := false
	while probe.call("running") and n < 20 * 60 * 5:
		await process_frame
		n += 1
		seen_progress = seen_progress or float(probe.get("progress")) > 0.0
	await _frames(4)
	print(
		(
			"AN MESSUNG verkehr_autos=%d laufzeit_ms=%.0f fehler=%s"
			% [probe.get("cars"), probe.get("ms"), probe.get("error")]
		)
	)
	_check("Verkehr: Fortschritt gemeldet", seen_progress)
	var lines: MeshInstance3D = _v.get("layer").get("lines")
	_check("Verkehr: Straßen eingefärbt", lines.mesh != null, str(probe.get("error")))


## A brush stroke under every terrain view changes the overlay picture; contours and
## slope recompute only the changed cells.
func _strokes() -> void:
	_cam.call("jump_to", _spot, 420.0)
	await _tool(&"terrain")
	await _key(KEY_1, true)
	_t.brush.radius = 60.0
	_t.brush.strength = 3.0
	var full := Vector2i(_t.field.cols, _t.field.rows)
	for i: int in [ViewCatalog.View.HOEHEN, ViewCatalog.View.STEIGUNG, ViewCatalog.View.WASSER]:
		await _use(i)
		await _frames(10)
		var before := root.get_texture().get_image()
		var raster: Image = _v.get("layer").call("raster")
		var data_before: PackedByteArray = (
			raster.get_data() if raster != null else PackedByteArray()
		)
		await _drag(_spot + Vector2(-70, 0), _spot + Vector2(70, 30), 30)
		await _idle()
		await _frames(12)
		var after := root.get_texture().get_image()
		var diff := _diff(before, after)
		var patch: Rect2i = _v.get("last_patch")
		raster = _v.get("layer").call("raster")
		var data_changed: bool = raster != null and raster.get_data() != data_before
		print("AN MESSUNG strich_%s bilddiff=%.4f flicken=%s" % [SHOTS[i], diff, patch])
		_check(
			"%s: Overlay folgt dem Strich" % SHOTS[i],
			diff > 0.002 and (data_changed or i == ViewCatalog.View.HOEHEN),
			"%.4f" % diff
		)
		if i != ViewCatalog.View.WASSER:
			var part := patch.size.x > 0 and patch.size.x < full.x and patch.size.y < full.y
			_check("%s: nur geänderter Bereich" % SHOTS[i], part, str(patch))
		await _shot("strich_" + SHOTS[i])
	print("AN MESSUNG abfluss_ms=%.1f" % float(_v.get("flow_ms")))
	await _tool(&"select")


func _use(i: int) -> void:
	_v.call("set_view", i)
	await _frames(3)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _fps(n: int) -> float:
	var t0 := Time.get_ticks_usec()
	await _frames(n)
	return float(n) / (float(Time.get_ticks_usec() - t0) / 1e6)


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("AN %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func _key(code: Key, shift: bool = false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.shift_pressed = shift
		root.push_input(e)
	await _frames(3)


func _shot(name: String) -> void:
	await _frames(4)
	root.get_texture().get_image().save_png("res://.tmp/shots/an_%s.png" % name)


func _tool(id: StringName) -> void:
	_bm.get("dock").emit_signal("tool_selected", id)
	await _frames(3)


func _idle() -> void:
	var n := 0
	while (_t.is_busy() or _t.view.is_busy()) and n < 3600:
		await process_frame
		n += 1


## Mean absolute difference of two pictures (sampled), 0…1.
func _diff(a: Image, b: Image) -> float:
	if a.get_size() != b.get_size():
		return 1.0
	var sum := 0.0
	var n := 0
	for y: int in range(0, a.get_height(), 6):
		for x: int in range(0, a.get_width(), 6):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			sum += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
			n += 1
	return sum / maxf(n * 3.0, 1.0)


func _mouse(e: InputEventMouse) -> void:
	var k := Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.position *= k
	e.global_position = e.position
	Input.parse_input_event(e)


func _move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	_mouse(e)


func _button(p: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = p
	_mouse(e)


func _screen(w: Vector2) -> Vector2:
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	var y: float = _t.field.height_at(w.x, w.y)
	return _cam.unproject_position(Vector3(w.x, y, w.y)) / k


func _drag(a: Vector2, b: Vector2, n: int) -> void:
	_move(_screen(a))
	await _frames(2)
	_button(_screen(a), true)
	for i: int in range(1, n + 1):
		_move(_screen(a.lerp(b, float(i) / n)))
		await process_frame
	_button(_screen(b), false)
	await _frames(2)


## A spot whose 140 m surroundings are not locked by streets (brush works there).
func _free_spot() -> Vector2:
	var f: Object = _t.field
	var mask: PackedByteArray = load("res://src/world/terrain/terrain_brush.gd").call(
		"road_mask", f, _bm.get("roads").editor.plan
	)
	var reach := 18
	var b: Rect2 = _bm.get("map").bounds.grow(-120.0)
	for iz: int in range(reach, f.rows - reach, 4):
		for ix: int in range(reach, f.cols - reach, 4):
			if b.has_point(f.center_of(ix, iz)) and _clear(f, mask, ix, iz, reach):
				return f.center_of(ix, iz)
	return b.get_center()


func _clear(f: Object, mask: PackedByteArray, cx: int, cz: int, reach: int) -> bool:
	for iz: int in range(cz - reach, cz + reach + 1, 2):
		for ix: int in range(cx - reach, cx + reach + 1, 2):
			if mask[f.idx(ix, iz)] == 1:
				return false
	return true
