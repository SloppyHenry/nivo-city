extends SceneTree
## Acceptance under water (night, play mode): fixed cameras, dive, mode change, pause, GPU time.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/unterwasser_test.gd [args]
## `editor`: the water works test map (river, basin with quay, dam lake) instead of Neontal.
## `kurz`: ground, fish, line series, dive (Neontal); line series only (editor).
## `gpu`: frame times too. `einfach`: simple stage. `vorher`: pictures of an older state (_aus).
## Pictures: .tmp/shots/unterwasser/. Untyped (--script).

const SHOTS := "res://.tmp/shots/unterwasser/%s.png"
## Neontal: name -> [eye (x, below surface, z), target (x, y offset to the surface, z)].
const CITY := {
	"neontal_blick_stadt": [Vector3(-10, -1.4, -505), Vector3(-10, -0.6, -470)],
	"neontal_nach_oben": [Vector3(0, -2.0, -515), Vector3(0.3, 6.0, -515.2)],
	"neontal_wasserlinie": [Vector3(-10, 0.0, -505), Vector3(-10, -6.0, -493)],
	"neontal_grund": [Vector3(10, -1.0, -515), Vector3(16, -2.6, -525)],
	"neontal_ufermauer": [Vector3(-30, -1.2, -482), Vector3(-30, -1.0, -466)],
	"neontal_pfeiler": [Vector3(222, -1.2, -506), Vector3(231, -1.0, -515)],
	"neontal_ufer_oben": [Vector3(-30, 30.0, -520), Vector3(-30, 0.0, -478)],
}
const EDITOR := {
	"editor_fluss": [Vector3(-250, -1.0, 0), Vector3(-240, -1.4, 12)],
	"editor_mauer": [Vector3(-244, -1.0, -350), Vector3(-236, -0.8, -350)],
	"kai_von_unten": [Vector3(230, -1.2, 5), Vector3(230, -0.4, 19)],
	"stausee_damm": [Vector3(-225, -1.5, 440), Vector3(-225, -1.5, 422)],
}

var _args: PackedStringArray
var _bm: Node = null
var _cam := Camera3D.new()
var _fails := 0
var _tag := ""


func _initialize() -> void:
	_args = OS.get_cmdline_user_args()
	_tag = ("_einfach" if _args.has("einfach") else "") + ("_aus" if _args.has("vorher") else "")
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://.tmp/shots/unterwasser")
	)
	Engine.set_meta(&"weather_forced", "regen")
	if _args.has("editor"):
		load("res://src/build/maps/map_library.gd").set("root", "user://karten_unterwasser_test")
		var src: Variant = load("res://src/world/maps/map_source.gd")
		src.set("active_dir", load("res://tools/dev/abnahme/wasserbau_map.gd").call("create"))
		src.call("reset")
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	if _args.has("einfach"):
		var g: Object = Settings.data.graphics
		g.set("light_quality", SettingsOptions.Quality.LOW)
		g.set("ssr", false)
		Settings.changed.emit(&"graphics")
	_bm = current_scene.get_node("BuildMode")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	await _frames(90)
	_bm.get("visuals").overlay.visible = false
	_cam.fov = 70.0
	_cam.far = 3000.0
	_sv().get_node("Scene3D").add_child(_cam)
	UnderwaterHaze.attach(_cam)
	_bm.call("enter_play")
	await _frames(240)
	# The water query of a map is set up by the figure (the play mode starts in the car).
	root.find_child("PlayerModeSwitch", true, false).call("put", Vector2(0, -440), 0.0, 1)
	await _frames(60)
	var views: Dictionary = EDITOR if _args.has("editor") else CITY
	if _args.has("kurz"):
		views = {} if _args.has("editor") else {"neontal_grund": CITY["neontal_grund"]}
	for v: String in views:
		await _shot(views[v], v + _tag)
		if _args.has("editor") and not _args.has("kurz"):
			# Above, exactly on and below the level at every place of the map.
			var eye: Vector3 = views[v][0]
			var to: Vector3 = views[v][1]
			var up := Vector3(0, 1.2 - eye.y, 0)
			await _shot([eye + up, to + up], v + "_ueber" + _tag)
			var on := Vector3(0, -eye.y, 0)
			await _shot([eye + on, to + on + Vector3(0, -0.3, 0)], v + "_linie" + _tag)
	if _args.has("kurz"):  # full stage proof of the line on the map, the dive in Neontal
		if not _args.has("editor"):
			await _debug_and_fish({})
		await _line_series(Vector3(-250, 0, 0) if _args.has("editor") else Vector3(0, 0, -515))
		if not _args.has("editor"):
			await _dive_and_switch()
		print("UNTERWASSER FERTIG fehler=%d" % _fails)
		quit()
		return
	await _debug_and_fish(views)
	await _line_series(Vector3(-250, 0, 0) if _args.has("editor") else Vector3(0, 0, -515))
	var help: GDScript = load("res://tools/dev/abnahme/unterwasser_hilfe.gd")
	help.call("report", root)
	help.call("checks", root, _args.has("editor"))
	await help.call(
		"wave",
		self,
		_cam,
		Vector3(-250, 0, 0) if _args.has("editor") else Vector3(0, 0, -515),
		_tag,
		_sv()
	)
	await _probe_above(Vector3(-250, 0, 0) if _args.has("editor") else Vector3(0, 0, -515))
	if not _args.has("editor"):
		if _args.has("gpu"):
			await _gpu_above_below()
		await _dive_and_switch()
	print("UNTERWASSER FERTIG fehler=%d" % _fails)
	quit()


func _surface(at: Vector3) -> float:
	var s: WaterSample = WaterQuery.at(at)
	check("wasser bei %s" % at, s.wet(), "tiefe=%.2f" % s.depth)
	return s.level if s.wet() else 0.0


func _place(view: Array) -> void:
	var lv := _surface(view[0])
	var eye: Vector3 = view[0] + Vector3(0, lv, 0)
	var to: Vector3 = view[1] + Vector3(0, lv, 0)
	_cam.look_at_from_position(
		eye, to, Vector3.UP if absf((to - eye).normalized().y) < 0.95 else Vector3.FORWARD
	)
	_cam.make_current()


func _shot(view: Array, name: String) -> void:
	_place(view)
	await _frames(45)
	await RenderingServer.frame_post_draw
	_sv().get_texture().get_image().save_png(SHOTS % name)
	print("UNTERWASSER BILD %s aktiv=%s" % [name, UnderwaterWorld.active])


## False-colour picture of the first two views (surface / solid / sky) and a fish school seen
## from 4 m.
func _debug_and_fish(views: Dictionary) -> void:
	var h := _cam.get_node("Unterwasser") as UnderwaterHaze
	var mat := h.material_override as ShaderMaterial
	mat.set_shader_parameter(&"debug_view", 1.0)
	for v: String in views.keys().slice(0, 3):
		await _shot(views[v], v + "_falschfarben" + _tag)
	mat.set_shader_parameter(&"debug_view", 0.0)
	var fish: Variant = h.world.life.nearest_fish(_cam.global_position) if h.world.life else null
	check("fische in der nähe", fish != null, "")
	if fish != null:
		var f: Vector3 = fish
		# The school swims on with real time (seconds per frame on llvmpipe): follow it.
		for i: int in 30:
			_cam.look_at_from_position(f + Vector3(3.2, 0.3, 1.4), f, Vector3.UP)
			await process_frame
			var next: Variant = h.world.life.nearest_fish(f)
			f = next if next != null else f
		var seen: int = h.world.life.fish_in_view(_cam)
		print("UNTERWASSER FISCH bei %s im_bild=%d" % [f, seen])
		check("fische im bild", seen > 0, "n=%d" % seen)
		await RenderingServer.frame_post_draw
		_sv().get_texture().get_image().save_png(
			SHOTS % ("fischschwarm" + ("_editor" if _args.has("editor") else "") + _tag)
		)


## Camera stepped through the drawn surface: every height must show water from above or the
## look from below, never neither (false colours mark the look).
func _line_series(at: Vector3) -> void:
	var s: WaterSample = WaterQuery.at(at)
	var surf := WaterQuery.drawn_at(s.level)
	var h := _cam.get_node("Unterwasser") as UnderwaterHaze
	_cam.make_current()  # the short run takes no view picture before, which would switch it
	for dy: float in [0.05, 0.01, 0.0, -0.01, -0.05, -0.3]:
		var eye := Vector3(at.x, surf + dy, at.z)
		_cam.look_at_from_position(eye, eye + Vector3(0, -0.15, -1), Vector3.UP)
		await _frames(20)
		await RenderingServer.frame_post_draw
		var name := (
			"linie_%+d_cm%s%s"
			% [roundi(dy * 100.0), "_editor" if _args.has("editor") else "", _tag]
		)
		_sv().get_texture().get_image().save_png(SHOTS % name)
		var info := "pegel=%.3f gezeichnet=%.3f kamera=%.3f" % [s.level, surf, eye.y]
		print("UNTERWASSER LINIE %s %s under=%.2f" % [name, info, h.under])
		check("testkamera aktiv " + name, _sv().get_camera_3d() == _cam, "")
	# under: the look is on (the near plane reaches the line), not "below"; at -30 cm it must be 1.
	check("unter wasser bei -30 cm", h.under > 0.99, "under=%.2f" % h.under)


## Which flat mesh lies above the eye at +5 cm over the drawn surface: lists them and takes a
## picture with each one hidden (linie_+5_ohne_N).
func _probe_above(at: Vector3) -> void:
	var s: WaterSample = WaterQuery.at(at)
	var eye := Vector3(at.x, WaterQuery.drawn_at(s.level) + 0.05, at.z)
	var found: Array[GeometryInstance3D] = []
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or g.is_ancestor_of(_cam):
			continue
		var box: AABB = g.global_transform * g.get_aabb()
		var inside := box.position.x <= eye.x and box.end.x >= eye.x
		inside = inside and box.position.z <= eye.z and box.end.z >= eye.z
		if inside and box.end.y > eye.y and box.position.y < eye.y + 3.0 and box.size.y < 1.5:
			found.append(g)
	for i: int in found.size():
		var g := found[i]
		var box: AABB = g.global_transform * g.get_aabb()
		print(
			(
				"UNTERWASSER FLAECHE %d %s %s y=%.3f..%.3f ebenen=%d"
				% [i, g.get_class(), g.get_path(), box.position.y, box.end.y, g.layers]
			)
		)
		g.visible = false
		_cam.look_at_from_position(eye, eye + Vector3(0, -0.15, -1), Vector3.UP)
		await _frames(20)
		await RenderingServer.frame_post_draw
		_sv().get_texture().get_image().save_png(SHOTS % ("linie_+5_ohne_%d%s" % [i, _tag]))
		g.visible = true


## GPU time at the same spot, eye 1 m above and 1.4 m below the surface.
func _gpu_above_below() -> void:
	var view: Array = CITY["neontal_blick_stadt"]
	for dy: float in [2.4, 0.0]:
		_place([view[0] + Vector3(0, dy, 0), view[1] + Vector3(0, dy, 0)])
		await _measure("ueber" if dy > 0.0 else "unter")


## Mean GPU time and frame time over 240 frames at the current camera.
func _measure(what: String) -> void:
	var rid := _sv().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await _frames(60)
	var gpu := 0.0
	var start := Time.get_ticks_usec()
	for i: int in 240:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var frame := (Time.get_ticks_usec() - start) / 240000.0
	print("UNTERWASSER GPU %s ms=%.3f bild=%.2f last=%s" % [what, gpu / 240.0, frame, _load()])


## The own figure dives in Neontal; pause and mode change under water must clear the sound.
func _dive_and_switch() -> void:
	var modes := root.find_child("PlayerModeSwitch", true, false)
	var part: GDScript = load("res://tools/dev/abnahme/schwimmen_part.gd")
	modes.call("put", Vector2(-20, -490), PI, 1)
	await _frames(60)
	var a: Node3D = modes.get("avatar")
	part.call("press", "ab", true, false)
	await _frames(150)
	var cam: Camera3D = a.get("camera")
	cam.make_current()
	await _frames(30)
	await RenderingServer.frame_post_draw
	_sv().get_texture().get_image().save_png(SHOTS % ("tauchen_spiel" + _tag))
	if _args.has("gpu"):
		await _measure("tauchen")
	part.call("press", "ab", false, false)
	var hz := cam.get_node_or_null("Unterwasser") as UnderwaterHaze
	var snd: UnderwaterSound = hz.world.sound if hz != null and hz.world != null else null
	check("klang gedämpft unter wasser", snd != null and snd.muffled, "")
	paused = true
	await _frames(5)
	check("pause: klang frei", snd != null and not snd.muffled, "")
	paused = false
	await _frames(5)
	check("nach pause wieder gedämpft", snd != null and snd.muffled, "")
	modes.call("put", Vector2(-20, -440), 0.0, 2)
	await _frames(60)
	check(
		"moduswechsel: klang frei", snd == null or not is_instance_valid(snd) or not snd.muffled, ""
	)
	check("moduswechsel: welt aus", not UnderwaterWorld.active, "")


func _load() -> String:
	var f := FileAccess.open("/proc/loadavg", FileAccess.READ)
	return f.get_line().get_slice(" ", 0) if f != null else "?"


func _sv() -> SubViewport:
	return _bm.get("_sv")


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func check(what: String, ok: bool, info: String) -> void:
	print("UNTERWASSER %s %s  %s" % ["OK" if ok else "FEHLER", what, info])
	if not ok:
		_fails += 1
