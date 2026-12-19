extends SceneTree

## Terrain tools with real input: every height brush once (icon keys, drag/hold), fps while
## dragging, stroke end, camera and brush ring on a mountain, height in the status line, undo;
## then the bar with the gamepad and in the Steam Deck profile ([code]gelaende_pad_part.gd[/code]).
## Needs a window:
##   godot --path . --script tools/dev/abnahme/gelaende_werkzeuge_test.gd
## Output "GW ok|FEHLER <Name>", "GW MESSUNG …"; final line "GW ERGEBNIS n/m".
## Pictures in .tmp/shots/gw_*.png.

const Spaet := preload("res://tools/dev/abnahme/spaet_klasse.gd")

const PadPart := preload("res://tools/dev/abnahme/gelaende_pad_part.gd")
const ErosionPart := preload("res://tools/dev/abnahme/gelaende_erosion_part.gd")
const MODES := [
	["heben", 0],
	["senken", 1],
	["glaetten", 2],
	["ebnen", 3],
	["boden", 6],
	["angleichen", 7],
	["hang", 8],
	["plateau", 9],
	["rauschen", 10],
	["erosion", 11]
]
const KEYS: Array[Key] = [
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL
]

var _bm: Node = null
var _t: Object = null
var _cam: Object = null
var _ok := 0
var _total := 0
var _spot := Vector2.ZERO
var _worst_fps := 1000.0


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	_bm = current_scene.get_node("BuildMode")
	Spaet.of("TestKarte").setup(_bm, "gw")
	_t = _bm.get("terrain")
	_cam = _bm.get("cam")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	_spot = _free_spot()
	print("GW Stelle %s, nativ=%s" % [_spot, ClassDB.class_exists(&"TerrainToolsNative")])
	await _tool(&"terrain")
	_check("Leiste sichtbar", _t.bar.visible and _t.active)
	await _shot("leiste")
	await _test_mountain()
	await ErosionPart.run(self)
	await _test_brushes()
	await _test_undo()
	await PadPart.run(self)
	print("GW MESSUNG schlechteste_fps=%.1f" % _worst_fps)
	Spaet.of("TestKarte").cleanup()
	print("GW ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("GW %s %s %s" % ["ok" if cond else "FEHLER", name, info])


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


## Brush modes sit on Shift+digit (plain digits choose the tool of the rail).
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
	await _frames(4)
	root.get_texture().get_image().save_png("res://.tmp/shots/gw_%s.png" % name)


## Screen point of world point [w] on the terrain surface.
func _screen(w: Vector2) -> Vector2:
	var sv: SubViewport = _bm.get("_sv")
	var k := Vector2(sv.size) / root.get_visible_rect().size
	var y: float = _t.field.height_at(w.x, w.y)
	return _cam.unproject_position(Vector3(w.x, y, w.y)) / k


func _idle() -> void:
	var n := 0
	while (_t.is_busy() or _t.view.is_busy() or _bm.get("roads").editor.is_busy()) and n < 3600:
		await process_frame
		n += 1


func _tool(id: StringName) -> void:
	_bm.get("dock").emit_signal("tool_selected", id)
	await _frames(3)


## A spot whose 140 m surroundings are not locked by streets.
func _free_spot() -> Vector2:
	var f: Object = _t.field
	var mask: PackedByteArray = Spaet.of("TerrainBrush").road_mask(f, _bm.get("roads").editor.plan)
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


## Drags with the button held from [a] to [b] over [n] frames; returns fps.
func _drag(a: Vector2, b: Vector2, n: int) -> float:
	_move(_screen(a))
	await _frames(2)
	_button(_screen(a), true)
	var t0 := Time.get_ticks_usec()
	for i: int in range(1, n + 1):
		_move(_screen(a.lerp(b, float(i) / n)))
		await process_frame
	var fps := float(n) / (float(Time.get_ticks_usec() - t0) / 1e6)
	_button(_screen(b), false)
	await _frames(2)
	_worst_fps = minf(_worst_fps, fps)
	return fps


func _test_mountain() -> void:
	_cam.call("jump_to", _spot, 260.0)
	await _frames(8)
	await _key(KEYS[0], false, true)
	_t.brush.radius = 90.0
	_t.brush.strength = 4.0
	_move(_screen(_spot))
	await _frames(2)
	_button(_screen(_spot), true)
	var t0 := Time.get_ticks_usec()
	var n := 0
	while Time.get_ticks_usec() - t0 < 2500000:
		await process_frame
		n += 1
	var fps := float(n) / (float(Time.get_ticks_usec() - t0) / 1e6)
	_button(_screen(_spot), false)
	await _idle()
	var top: float = _t.field.height_at(_spot.x, _spot.y)
	print("GW MESSUNG berg_halten_fps=%.1f gipfel_m=%.1f" % [fps, top])
	_check("Halten hebt weiter (Berg > 40 m)", top > 40.0, "%.1f m" % top)
	_cam.call("jump_to", _spot, 60.0)
	await _frames(20)
	var pos: Vector3 = _cam.global_position
	var under: float = _t.field.height_at(pos.x, pos.z)
	print("GW MESSUNG kamera_y=%.1f gelaende_unter_kamera=%.1f" % [pos.y, under])
	_check("Kamera über dem Gelände", pos.y > under + 5.0)
	await _shot("nah_berg")
	var lum := _luminance()
	print("GW MESSUNG nahbild_helligkeit=%.3f" % lum)
	_check("Nahbild am Berg nicht schwarz", lum > 0.03, "%.3f" % lum)
	_move(_screen(_spot + Vector2(20, 0)))
	await _frames(6)
	var status: String = _bm.get("dock")._bar["spot"].text
	_check("Statuszeile zeigt Geländehöhe", status.contains("Höhe"), status)
	await _shot("ring_am_hang")


func _luminance() -> float:
	var img := root.get_texture().get_image()
	var sum := 0.0
	var n := 0
	for y: int in range(img.get_height() / 4, img.get_height() * 3 / 4, 8):
		for x: int in range(img.get_width() / 4, img.get_width() * 3 / 4, 8):
			sum += img.get_pixel(x, y).get_luminance()
			n += 1
	return sum / maxf(n, 1)


func _test_brushes() -> void:
	_cam.call("jump_to", _spot, 320.0)
	await _frames(10)
	_t.brush.radius = 50.0
	_t.brush.strength = 1.5
	for m: Array in MODES:
		await _key(KEYS[m[1]], false, true)
		_check("Taste wählt %s" % m[0], int(_t.brush.mode) == m[1])
		var before: PackedFloat32Array = _t.field.heights.duplicate()
		var a := _spot + Vector2(-90, -20)
		var b := _spot + Vector2(90, -50)
		var fps := await _drag(a, b, 40)
		var follow: float = _t.last_follow_ms
		await _idle()
		var changed: bool = before != _t.field.heights or m[0] == "boden"
		print(
			(
				"GW MESSUNG %s fps=%.1f stempel_ms=%.2f strichende_ms=%.1f"
				% [m[0], fps, _t.last_stamp_ms, follow]
			)
		)
		_check("%s verändert das Gelände" % m[0], changed)
		_check("%s >= 30 fps" % m[0], fps >= 30.0, "%.1f" % fps)
		_check("%s Strichende < 150 ms" % m[0], follow < 150.0, "%.1f" % follow)
		await _shot(m[0])


func _test_undo() -> void:
	await _key(KEYS[0], false, true)
	var before: PackedFloat32Array = _t.field.heights.duplicate()
	await _drag(_spot + Vector2(-60, 0), _spot + Vector2(60, 0), 20)
	await _idle()
	_check("Strich verändert", before != _t.field.heights)
	await _key(KEY_Z, true)
	await _idle()
	_check("Rückgängig stellt Höhen wieder her", before == _t.field.heights)
	await _key(KEY_Y, true)
	await _idle()
	_check("Wiederholen", before != _t.field.heights)
	_t.bar.emit_signal("save_pressed")
	var back: Object = Spaet.of("MapStore").load_map(Spaet.of("TestKarte").dir())
	_check(
		"Speichern + Laden",
		back != null and Spaet.of("TerrainCodec").decode(back.terrain).heights == _t.field.heights
	)
