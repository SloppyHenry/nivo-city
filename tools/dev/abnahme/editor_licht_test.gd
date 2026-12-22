extends SceneTree
## Window run for the working light of the map editor (start through tools/dev/start.gd):
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/editor_licht_test.gd
##     leer|neontal|strasse
## Takes every view twice, in game light ("vorher") and working light ("nachher"), and
## checks that leaving the editor brings the game light back completely.
## Output "EL ok|FEHLER <name>", last line "EL ERGEBNIS n/m"; pictures in res://.tmp/shots/.

const ROOT := "user://karten_licht_test"
var _bm: Node = null
var _kind := "leer"
var _ok := 0
var _total := 0


func _initialize() -> void:
	for k: String in ["neontal", "strasse"]:
		if OS.get_cmdline_user_args().has(k):
			_kind = k
	Engine.set_meta(&"weather_forced", "schnee")
	MapLibrary.root = ROOT
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	if _kind != "neontal":
		MapSource.active_dir = _make_map()
		MapSource.reset()
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	await _frames(240)
	_bm = current_scene.get_node("BuildMode")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_check("Arbeitslicht ist Standard", bool(_light().on))
	match _kind:
		"neontal":
			await _pair("neontal_weit", Vector2(0, 0), 520.0)
			await _pair("neontal_nah", Vector2(0, 0), 110.0)
			await _pair("neontal_dunkle_haeuser", Vector2(-330, -60), 150.0)
			await _pair("neontal_wasser", Vector2(-420, 120), 260.0)
			for tool: StringName in [&"terrain", &"house"]:
				_bm.get("dock").emit_signal("tool_selected", tool)
				await _mouse()
				await _pair("neontal_werkzeug_" + tool, Vector2(560, 250), 160.0)
			_bm.get("dock").emit_signal("tool_selected", &"select")
		"strasse":
			await _streets()
		_:
			await _pair("leer", Vector2(0, 0), 400.0)
	await _test_back()
	print("EL ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


## Flat land, a river, a mountain and one patch of every soil.
func _make_map() -> String:
	if _kind == "leer":
		var m := MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 7, "Leer")
		return MapLibrary.user_dir(MapLibrary.save_as(m, "Leer"))
	var dir := P2Map.create()
	var map := MapStore.load_map(dir)
	var f := TerrainCodec.decode(map.terrain)
	var soils := [HeightField.Soil.FELD, HeightField.Soil.WALD, HeightField.Soil.OEDLAND]
	for i: int in soils.size():
		for z: int in range(110, 190, 4):
			for x: int in range(-150 + i * 90, -80 + i * 90, 4):
				var c := f.cell_of(x, z)
				f.soil[f.idx(c.x, c.y)] = soils[i]
	map.terrain = TerrainCodec.encode(f)
	return MapLibrary.user_dir(MapLibrary.save_as(map, "Licht"))


func _streets() -> void:
	var run: Variant = load("res://tools/dev/abnahme/p2_run.gd").new()
	run.tree = self
	run.root = root
	run.bm = _bm
	run.roads = _bm.get("roads")
	run.terrain = _bm.get("terrain")
	run.map = _bm.get("map")
	run.cam = _bm.get("cam")
	while not run.roads.store.is_ready():
		await process_frame
	await run.idle()
	_bm.get("dock").emit_signal("tool_selected", &"street")
	await _frames(3)
	run.roads.bar.select_class("GRID")
	await run.build(Vector2(-400, -50), Vector2(-100, -50), 0, 0, 0)
	await run.build(Vector2(0, -150), Vector2(0, 100), 0, 0, 0)
	await run.build(Vector2(40, -300), Vector2(560, -300), 0, 0, 0)
	var tool: RoadTool = run.roads.tool
	tool.motion(Vector2(0, 0), false, 300.0, Vector2(640, 400))
	tool.press()
	tool.motion(Vector2(130, 40), false, 300.0, Vector2(640, 400))
	await _pair("strassenbau", Vector2(20, 20), 200.0)
	await _pair("strassenbau_nah", Vector2(10, 10), 60.0)
	tool.cancel()
	await _pair("boeden_fluss_berg", Vector2(20, 110), 480.0)
	await _pair("bruecke_wasser", Vector2(-250, -50), 130.0)
	await _key(KEY_O)
	await _pair("untergrund", Vector2(300, -300), 300.0)
	await _key(KEY_O)


## The same view in game light and in working light.
func _pair(name: String, at: Vector2, above: float) -> void:
	var cam: Object = _bm.get("cam")
	WasserPfad.look(cam, _bm.get("terrain").field, at, above)
	await _frames(3)
	await _mouse()
	await _key(KEY_T)
	var before := await _shot(name + "_vorher")
	await _key(KEY_T)
	var after := await _shot(name + "_nachher")
	print("EL HELLIGKEIT %s vorher %s nachher %s" % [name, before, after])
	_check("Gut lesbar hell: " + name, after.x > 0.3 and after.x < 0.75)
	_check("Nicht ausgebrannt: " + name, after.y < 0.03)


## Play and preview show the pure game light; back in the editor the working light returns.
func _test_back() -> void:
	var game: Environment = _bm.get("_env")
	var values := _state(game)
	await _key(KEY_F5)
	await _frames(60)
	var sv: SubViewport = _bm.get("_sv")
	var sun := sv.find_child("Arbeitslicht", true, false) as Light3D
	_check("Vorschau: Spiel-Umgebung", sv.get_camera_3d().environment == null)
	_check("Vorschau: Arbeitslicht aus", not sun.visible and not _light().on)
	for mat: ShaderMaterial in _bm.get("terrain").view.materials():
		_check("Vorschau: Gelände wie im Spiel", mat.get_shader_parameter(&"gain") == null)
	await _shot(_kind + "_vorschau")
	await _key(KEY_TAB)
	await _frames(20)
	_check("Vogelperspektive: Spiellicht", sv.get_camera_3d().environment == null)
	await _key(KEY_TAB)
	await _key(KEY_ESCAPE)
	await _frames(40)
	_check("Zurück im Editor: Arbeitslicht", _light().on and sun.visible)
	_check("Spiel-Umgebung unverändert", _state(game) == values)


func _state(env: Environment) -> Dictionary:
	var out := {}
	for p: Dictionary in env.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_STORAGE and p["type"] != TYPE_OBJECT:
			out[p["name"]] = env.get(p["name"])
	return out


func _light() -> BuildDaylight:
	return _bm.get("daylight")


func _check(name: String, cond: bool) -> void:
	_total += 1
	if cond:
		_ok += 1
	print("EL %s %s" % ["ok" if cond else "FEHLER", name])


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


## Saves the window picture; returns mean brightness and share of burnt out pixels of the
## centre part (without the bars).
func _shot(name: String) -> Vector2:
	await _frames(25)
	var img := root.get_texture().get_image()
	img.save_png("res://.tmp/shots/el_%s.png" % name)
	var size := img.get_size()
	var mid := img.get_region(Rect2i(size / 4, size / 2))
	mid.convert(Image.FORMAT_L8)
	var sum := 0
	var burnt := 0
	var data := mid.get_data()
	for i: int in range(0, data.size(), 16):
		sum += data[i]
		burnt += 1 if data[i] >= 250 else 0
	return Vector2(sum / 255.0, burnt) / (data.size() / 16.0)


## Moves the mouse near the centre, so brush ring and ghost house show.
func _mouse() -> void:
	for i: int in 3:
		var e := InputEventMouseMotion.new()
		e.position = Vector2(DisplayServer.window_get_size()) * 0.5 + Vector2(i, 0)
		e.global_position = e.position
		e.relative = Vector2.ONE
		Input.parse_input_event(e)
		await _frames(3)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(3)
