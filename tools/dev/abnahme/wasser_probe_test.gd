extends SceneTree
## Pictures and render times of the water surface, old look against new look, in one run.
## Fixed cameras at night in the 3D view only: a quay basin, b shore wall flat over the river,
## c lake at the dam crest (own test map, [WasserbauMap]); d river in front of the Neontal
## skyline flat over the water, e the same place from above.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/wasser_probe_test.gd <args>
## Args: `neontal` (d, e instead of a-c), `ursache` (switch mist, streaks and ground off one by
## one), `messen` (GPU time per look), `spiel` (play mode),
## `kurz` (only b or d, old against simple, fewer rounds),
## `fahrt` (ride along the river), `folge` (5 pictures 0.5 s apart at b), `bilder`.
## Pictures: .tmp/shots/wasser_probe/. Untyped (--script).

const Views := preload("res://tools/dev/abnahme/wasser_probe_part.gd")
const Ride := preload("res://tools/dev/abnahme/wasser_probe_fahrt.gd")
const LIB := "user://karten_wasserprobe_test"
const SHOTS := "res://.tmp/shots/wasser_probe/%s.png"
const RENDER_HEIGHT := 720
## Look -> [new surface, graphics.ssr]
const LOOKS := {
	"vorher": [false, false],
	"vorher_ssr": [false, true],
	"einfach": [true, false],
	"voll": [true, true],
}
## Measured larger than played: at 720 lines the card idles between frames, clocks down and the
## times of the same picture scatter by half.
const MEASURE_SIZE := Vector2i(3840, 2160)
const ROUNDS := 8
const FRAMES := 40

var _args: PackedStringArray
var _bm: Node = null
var _cam := Camera3D.new()
var _views := {}
var _looks: Array = LOOKS.keys()
var _rounds := ROUNDS


func _initialize() -> void:
	_args = OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://.tmp/shots/wasser_probe")
	)
	Engine.set_meta(&"weather_forced", "klar")
	load("res://src/build/maps/map_library.gd").set("root", LIB)
	if not _args.has("neontal"):
		var dir: String = load("res://tools/dev/abnahme/wasserbau_map.gd").call("create")
		var src: Variant = load("res://src/world/maps/map_source.gd")
		src.set("active_dir", dir)
		src.call("reset")
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_bm = current_scene.get_node("BuildMode")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	await _frames(90)
	await _idle()
	_bm.get("visuals").overlay.visible = false
	_settings().graphics.render_height = RENDER_HEIGHT
	_cam.fov = 55.0
	_cam.far = 4000.0
	_sv().get_node("Scene3D").add_child(_cam)
	_cam.make_current()
	_views = Views.plan(_args.has("neontal"), _bm.get("terrain").field.waters.works.list)
	if _args.has("kurz"):
		var v := "d" if _args.has("neontal") else "b"
		_views = {v: _views[v]}
		_looks = ["vorher", "einfach"]
		_rounds = 4
	if _args.has("spiel"):
		_bm.call("enter_play")
		await _frames(240)
	if _args.has("ursache"):
		await _causes()
	if _args.has("bilder"):
		await _pictures()
	if _args.has("folge"):
		await _sequence()
	if _args.has("messen"):
		await _measure()
	if _args.has("fahrt"):
		await Ride.new().run(self, _bm, _cam, _args.has("ohnezuerst"))
	print("WASSERPROBE FERTIG")
	quit()


func _pictures() -> void:
	for look: String in _looks:
		_look(look)
		for v: String in _views:
			await _shot(v, "%s_%s%s" % [v, look, "_spiel" if _args.has("spiel") else ""])
			if look == "einfach" and _args.has("rundum"):
				Ride.save(root.find_child("Stadtspiegel", true, false), "rundum_" + v)


func _sequence() -> void:
	for look: String in ["einfach", "voll"]:
		_look(look)
		_aim("b")
		await _frames(40)
		var t0 := Time.get_ticks_msec()
		for i: int in 5:
			while Time.get_ticks_msec() - t0 < i * 500:
				await process_frame
			await RenderingServer.frame_post_draw
			_sv().get_texture().get_image().save_png(SHOTS % ("b_folge_%s_%d" % [look, i]))


## Old look with one suspect switched off at a time.
func _causes() -> void:
	_look("vorher")
	var mist: Array = root.find_children("WasserNebel", "", true, false)
	var tiles: Object = _bm.get("terrain").view
	var mats := {}
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var m := (n as MeshInstance3D).material_override as ShaderMaterial
		if (
			m != null
			and m.shader == WaterMaterial.OLD
			and m.get_shader_parameter(&"spark_color") != null
		):
			mats[m] = m.get_shader_parameter(&"spark_color")
	print("WASSERPROBE URSACHE nebel=%d materialien=%d" % [mist.size(), mats.size()])
	for v: String in _views:
		await _shot(v, "ursache_%s_0_alles" % v)
		for n: Node in mist:
			n.set("visible", false)
		await _shot(v, "ursache_%s_1_ohne_nebel" % v)
		for m: ShaderMaterial in mats:
			m.set_shader_parameter(&"spark_color", Color.BLACK)
		await _shot(v, "ursache_%s_2_ohne_nebel_streifen" % v)
		for m: ShaderMaterial in mats:
			m.set_shader_parameter(&"spark_color", mats[m])
		for n: Node in mist:
			n.set("visible", true)
		tiles.set("visible", false)
		await _shot(v, "ursache_%s_3_ohne_untergrund" % v)
		tiles.set("visible", true)
		for m: ShaderMaterial in mats:
			m.shader = _whole_hash()
		await _shot(v, "ursache_%s_4_ganzzahl_hash" % v)
		for m: ShaderMaterial in mats:
			m.shader = WaterMaterial.OLD


## The old water shader with the integer hash of the mist instead of fract(sin()).
func _whole_hash() -> Shader:
	var cut := func(code: String) -> String:
		var a := code.find("float hash(")
		return code.substr(a, code.find("float noise(") - a)
	var out := Shader.new()
	var good: String = cut.call(WaterMist.SHADER.code)
	out.code = WaterMaterial.OLD.code.replace(cut.call(WaterMaterial.OLD.code), good)
	return out


func _measure() -> void:
	var rid := _sv().get_viewport_rid()
	_look("vorher")
	_sv().size = MEASURE_SIZE
	await _frames(60)
	RenderingServer.viewport_set_measure_render_time(rid, true)
	print(
		(
			"WASSERPROBE GERÄT %s aufloesung=%s last=%s"
			% [RenderingServer.get_video_adapter_name(), _sv().size, _load()]
		)
	)
	for v: String in _views:
		_aim(v)
		await _frames(30)
		var gpu := {}
		var ms := {}
		for r: int in _rounds:
			for look: String in _looks:
				_look(look)
				_sv().size = MEASURE_SIZE
				await _frames(10)
				var t0 := Time.get_ticks_usec()
				for i: int in FRAMES:
					await process_frame
					gpu.get_or_add(look, []).append(
						RenderingServer.viewport_get_measured_render_time_gpu(rid)
					)
				ms.get_or_add(look, []).append((Time.get_ticks_usec() - t0) / 1000.0 / FRAMES)
		for look: String in _looks:
			var g: Array = gpu[look]
			var m: Array = ms[look]
			g.sort()
			m.sort()
			var mid: float = m[m.size() / 2]
			print(
				(
					"WASSERPROBE MESSUNG %s %-10s gpu_ms=%.3f (viertel %.3f) bild_ms=%.2f fps=%.0f last=%s"
					% [v, look, g[g.size() / 2], g[g.size() / 4], mid, 1000.0 / mid, _load()]
				)
			)


func _load() -> String:
	var out := []
	OS.execute("uptime", [], out)
	return str(out[0]).get_slice("average", 1).trim_prefix("s").trim_prefix(":").strip_edges()


func _look(look: String) -> void:
	var wm: Variant = load("res://src/world/terrain/water/water_material.gd")
	wm.set("fresh", LOOKS[look][0])
	# Here ssr alone chooses the level, so that both are measured with the same lights.
	wm.set("full_from", 0)
	var s: Node = root.get_node("Settings")
	_settings().graphics.ssr = LOOKS[look][1]
	s.emit_signal(&"changed", &"graphics")


func _settings() -> Object:
	return root.get_node("Settings").get("data")


func _aim(v: String) -> void:
	_cam.look_at_from_position(_views[v][0], _views[v][1], Vector3.UP)
	_cam.make_current()


func _shot(v: String, name: String) -> void:
	_aim(v)
	await _idle()
	await _frames(45)
	await RenderingServer.frame_post_draw
	_sv().get_texture().get_image().save_png(SHOTS % name)


func _sv() -> SubViewport:
	return _bm.get("_sv")


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _idle() -> void:
	var t: Object = _bm.get("terrain")
	var n := 0
	while (t.is_busy() or t.view.is_busy() or _bm.get("roads").editor.is_busy()) and n < 3600:
		await process_frame
		n += 1
