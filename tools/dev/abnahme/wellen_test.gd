extends SceneTree
## Acceptance of the waves made by movement ([WaveField]), night, play mode.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/wellen_test.gd <args>
## Args: `feld` (measures one ring on the field: spreads, dies down, runs back from a wall),
## `messen` (GPU and CPU time at the Neontal river with and without the field, same run),
## `neontal` (pictures: swimmer, wading, car, rain), `editor` (test map: jump into the basin,
## quay wall, waterfall foot). Pictures: .tmp/shots/wellen/. Untyped (--script).

const SHOTS := "res://.tmp/shots/wellen/%s.png"
## Field measurement far off the map: water everywhere, a wall from x = WALL on (if on).
const LAB := Vector2(5000, 5000)
const WALL := 3.0

var _args: PackedStringArray
var _bm: Node = null
var _cam := Camera3D.new()
var _fails := 0
var _part: GDScript = load("res://tools/dev/abnahme/wellen_part.gd")


func _initialize() -> void:
	_args = OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/shots/wellen"))
	Engine.set_meta(&"weather_forced", "klar")
	if _args.has("editor") or _args.has("boote") or _args.has("bahn"):
		load("res://src/build/maps/map_library.gd").set("root", "user://karten_wellen_test")
		var src: Variant = load("res://src/world/maps/map_source.gd")
		src.set("active_dir", load("res://tools/dev/abnahme/wasserbau_map.gd").call("create"))
		src.call("reset")
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	await frames(90)
	_bm.get("visuals").overlay.visible = false
	_cam.fov = 60.0
	_cam.far = 3000.0
	sv().get_node("Scene3D").add_child(_cam)
	_bm.call("enter_play")
	await frames(240)
	if _args.has("feld"):
		await _field_lab()
	if _args.has("messen"):
		await _measure()
	if _args.has("neontal"):
		await _part.call("neontal", self)
	if _args.has("editor"):
		await _part.call("editor", self)
	if _args.has("bahn"):
		await _boats().call("scout", self)
	if _args.has("boote"):
		await _boats().call("boats", self)
	print("WELLEN FERTIG fehler=%d" % _fails)
	quit()


func _boats() -> GDScript:
	return load("res://tools/dev/abnahme/boote_part.gd")


func field() -> Node:
	return root.find_children("*", "WaveField", true, false)[0]


func _lab_samples(pts: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p: Vector2 in pts:
		var wet := not _wall_on or p.x - LAB.x < WALL
		out.append_array([0.0 if wet else NAN, -2.0, 2.0 if wet else 0.0, 0.0, 0.0])
	return out


## Height of the field at world point p (lab), read back from the GPU.
func _h(img: Image, f: Node, p: Vector2) -> float:
	var uv: Vector2 = f.get("grid").call("uv_of", p)
	var n := img.get_width()
	return img.get_pixel(clampi(int(uv.x * n), 0, n - 1), clampi(int(uv.y * n), 0, n - 1)).r


func _lab_steps(f: Node, n: int, drops: Array[Vector4]) -> Image:
	for i: int in n:
		f.call("step", LAB, drops if i == 0 else ([] as Array[Vector4]))
		await RenderingServer.frame_post_draw
	return f.call("current_texture").get_image()


## Ring from one drop at LAB: radius grows, energy falls, the wall sends it back.
func _field_lab() -> void:
	var f := field()
	f.set_process(false)
	var prof := []
	var free: float = await _lab_run(f, false, prof)
	var walled: float = await _lab_run(f, true, [])
	print("WELLEN RING radius_m=%s" % [prof])
	var grew: bool = prof[1].x > prof[0].x and prof[3].x > prof[2].x
	check("feld: Ring breitet sich aus", grew, "%s" % [prof])
	# Only printed: the sum past the midline cannot tell the reflected arc apart, the picture
	# labor_ring_trifft_mauer_feld shows it. tests/unit/test_wave_field.gd checks the reflection
	# on the CPU copy of the step (tests/helpers/wave_reference.gd).
	print("WELLEN MAUER mit=%.5f ohne=%.5f (nur Angabe)" % [walled, free])
	var img: Image = await _lab_steps(f, 240, [])
	var e_late := _energy(img)
	print("WELLEN ENERGIE frueh=%.4f spaet=%.6f" % [_e_early, e_late])
	check("feld: klingt ab", e_late < _e_early * 0.1, "")
	f.set("sample_fn", Callable())
	f.set_process(true)


var _wall_on := true
var _e_early := 0.0


## One drop at LAB with or without the wall WALL m east; fills [param prof] with the ring front
## and returns how much wave passes x = WALL / 2 after the first front.
func _lab_run(f: Node, wall: bool, prof: Array) -> float:
	_wall_on = wall
	f.set("sample_fn", _lab_samples)
	f.call("refresh_mask", LAB)
	f.get("grid").call("place", LAB)
	await _lab_steps(f, 60, [])
	var drop: Array[Vector4] = [Vector4(LAB.x, LAB.y, 0.5, 0.3)]
	var img: Image = await _lab_steps(f, 1, drop)
	field_view(f).save_png(SHOTS % ("labor_start_feld" if wall else "labor_frei_start_feld"))
	for k: int in 4:
		img = await _lab_steps(f, 6, [])
		prof.append(_ring(img, f))
	_e_early = _energy(img)
	# Highest wave at x = WALL / 2 after the first ring has passed (no loss in the lab).
	f.call("set_damping", 1.0)
	await _lab_steps(f, 26, [])
	var peak := 0.0
	for k: int in 50:
		img = await _lab_steps(f, 2, [])
		peak = maxf(peak, absf(_h(img, f, LAB + Vector2(WALL * 0.5, 0))))
		if wall and k == 35:
			field_view(f).save_png(SHOTS % "labor_ring_trifft_mauer_feld")
	f.call("set_damping", WaveField.DAMPING)
	var sum := peak
	field_view(f).save_png(SHOTS % ("labor_mauer_feld" if wall else "labor_frei_feld"))
	return sum


## Front of the ring west of LAB: (farthest distance in m where the wave is above a fifth of
## its highest point on the row, that highest point).
func _ring(img: Image, f: Node) -> Vector2:
	var t: float = f.get("grid").call("texel")
	var hs := []
	var top := 0.0
	for i: int in int(18.0 / t):
		hs.append(absf(_h(img, f, LAB - Vector2(i * t, 0))))
		top = maxf(top, hs[i])
	var front := 0.0
	for i: int in hs.size():
		if hs[i] > top * 0.2:
			front = i * t
	return Vector2(front, top)


func _energy(img: Image) -> float:
	var s := 0.0
	for y: int in range(0, img.get_height(), 2):
		for x: int in range(0, img.get_width(), 2):
			s += img.get_pixel(x, y).r ** 2
	return s


## Same view of the Neontal river with the field resting and running, GPU time of the 3D view
## and of the field's own viewports, CPU time of the field.
func _measure() -> void:
	var at := Vector3(-20, 0, -490)
	_cam.look_at_from_position(Vector3(-30, 1.7, -470), Vector3(20, 0, -540), Vector3.UP)
	_cam.make_current()
	var f := field()
	for run: String in ["ohne", "mit", "ohne2", "mit2"]:
		var on := run.begins_with("mit")
		f.set_process(on)
		if not on:
			f.call("_rest")
		await frames(30)
		var ms: Array = await _part.call("gpu_ms", self, f, on, at)
		print(
			(
				"WELLEN MESSEN %s gpu_ms=%.3f feld_gpu_ms=%.3f cpu_ms=%.3f last=%s"
				% [run, ms[0], ms[1], ms[2], _load()]
			)
		)
	f.set_process(true)


func _load() -> String:
	var fa := FileAccess.open("/proc/loadavg", FileAccess.READ)
	return fa.get_line().get_slice(" ", 0) if fa != null else "?"


func sv() -> SubViewport:
	return _bm.get("_sv")


func cam() -> Camera3D:
	return _cam


## Name used by schwimmen_part.gd.
func _frames(n: int) -> void:
	await frames(n)


func frames(n: int) -> void:
	for i: int in n:
		await process_frame


## Picture [param name], the field next to it ([method field_view]) and, with
## [param bare], the same picture without waves and rain rings.
func shot(name: String, bare := false) -> void:
	await RenderingServer.frame_post_draw
	sv().get_texture().get_image().save_png(SHOTS % name)
	var f := field()
	field_view(f).save_png(SHOTS % (name + "_feld"))
	var mi: Image = f.get("mask_img")
	var wet := 0
	if mi != null:
		for b: int in mi.get_data():
			wet += 1 if b > 127 else 0
	var g: Object = f.get("grid")
	var st: Image = f.call("current_texture").get_image()
	var lo := 0.0
	var hi := 0.0
	for y: int in range(0, st.get_height(), 2):
		for x: int in range(0, st.get_width(), 2):
			var r := st.get_pixel(x, y).r
			lo = minf(lo, r)
			hi = maxf(hi, r)
	print(
		(
			"WELLEN BILD %s pegel=%.2f maske_nass=%d feld_laeuft=%s hoehe_max=%.3f (%.3f..%.3f fmt=%d)"
			% [name, g.get("level"), wet, f.get("running"), maxf(-lo, hi), lo, hi, st.get_format()]
		)
	)
	if not bare:
		return
	f.set_process(false)
	RenderingServer.global_shader_parameter_set(&"wave_info", Vector4.ZERO)
	await frames(2)
	await RenderingServer.frame_post_draw
	sv().get_texture().get_image().save_png(SHOTS % (name + "_ohne"))
	f.set_process(true)


## The field as a picture: height grey (0.5 = rest), mask red (water), foam green, the
## field's middle as a white cross.
func field_view(f: Node) -> Image:
	var st: Image = f.call("current_texture").get_image()
	var mask: Image = f.get("mask_img")
	var g: Object = f.get("grid")
	var r: Vector4 = g.call("mask_rect")
	var n := st.get_width()
	var out := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y: int in n:
		for x: int in n:
			var c := st.get_pixel(x, y)
			var w := 0.0
			if mask != null:
				var mu := (
					(Vector2(x, y) + Vector2.ONE * 0.5) / n * Vector2(r.z, r.w) + Vector2(r.x, r.y)
				)
				var mx := clampi(int(mu.x * mask.get_width()), 0, mask.get_width() - 1)
				var my := clampi(int(mu.y * mask.get_height()), 0, mask.get_height() - 1)
				w = mask.get_pixel(mx, my).r
			var grey := clampf(0.5 + c.r * 3.0, 0.0, 1.0)
			out.set_pixel(x, y, Color(grey * 0.7 + w * 0.3, grey * 0.7 + c.b * 0.3, grey * 0.7))
	for k: int in range(-6, 7):
		out.set_pixel(n / 2 + k, n / 2, Color.WHITE)
		out.set_pixel(n / 2, n / 2 + k, Color.WHITE)
	return out


func check(what: String, ok: bool, info: String) -> void:
	print("WELLEN %s %s  %s" % ["OK" if ok else "FEHLER", what, info])
	if not ok:
		_fails += 1
