extends SceneTree
## Acceptance pictures of living water (swimming, diving; cars and falls: sturz_test.gd), night, play mode.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/schwimmen_test.gd <args>
## Args: `bett` (river bed, fixed cameras), `messen` (frame rate), `tauchen` (gear). Untyped.

const SHOTS := "res://.tmp/shots/schwimmen/%s.png"
## Fixed cameras at the Neontal river: name -> [eye, target].
const BED_VIEWS := {
	"ufer_bett_oben": [Vector3(-30, 40, -600), Vector3(0, -2, -515)],
	"ufer_bett_seite": [Vector3(-40, 1.2, -470), Vector3(-10, -1.5, -530)],
	"bruecke_pfeiler": [Vector3(196, 0.4, -482), Vector3(231, -1.5, -515)],
	"ufer_flach": [Vector3(-60, 0.4, -474), Vector3(-20, -0.4, -490)],
}

var _args: PackedStringArray
var _bm: Node = null
var _cam := Camera3D.new()
var _fails := 0
var _query: GDScript = load("res://src/world/terrain/water/water_query.gd")
var _part: GDScript = load("res://tools/dev/abnahme/schwimmen_part.gd")


func _initialize() -> void:
	_args = OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://.tmp/shots/schwimmen")
	)
	Engine.set_meta(&"weather_forced", "klar")
	if _args.has("editor"):
		load("res://src/build/maps/map_library.gd").set("root", "user://karten_schwimmen_test")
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
	await _frames(90)
	_bm.get("visuals").overlay.visible = false
	_cam.fov = 60.0
	_cam.far = 3000.0
	_sv().get_node("Scene3D").add_child(_cam)
	_bm.call("enter_play")
	await _frames(240)
	if _args.has("bett"):
		_probe_bed()
		for v: String in BED_VIEWS:
			await _shot(BED_VIEWS[v], v)
	if _args.has("bestand"):
		_part.call("things_in_water", _sv().get_node("Scene3D"))
	if _args.has("laterne"):
		await _lamp_before_after()
	if _args.has("laufen"):
		await _walk_scenarios()
	if _args.has("tauchen"):
		await load("res://tools/dev/abnahme/tauchen_part.gd").call("run", self, _modes())
	if _args.has("editor"):
		await _editor_scenarios()
	if _args.has("messen"):
		await _measure("fluss")
	print("SCHWIMMEN FERTIG fehler=%d" % _fails)
	quit()


func _probe_bed() -> void:
	for p: Vector2 in [Vector2(0, -515), Vector2(0, -480), Vector2(0, -470), Vector2(231, -515)]:
		var s: Object = _query.call("at", p)
		print(
			(
				"SCHWIMMEN BETT %s pegel=%.2f grund=%.2f tiefe=%.2f strom=%s"
				% [p, s.level, s.bed, s.depth, s.flow]
			)
		)


func _measure(label: String) -> void:
	_cam.look_at_from_position(Vector3(-30, 1.7, -470), Vector3(20, 0, -540), Vector3.UP)
	_cam.make_current()
	await _frames(60)
	var t0 := Time.get_ticks_usec()
	for i: int in 120:
		await process_frame
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / 120.0
	print("SCHWIMMEN BILDRATE %s bild_ms=%.2f fps=%.0f last=%s" % [label, ms, 1000.0 / ms, _load()])


func _load() -> String:
	var f := FileAccess.open("/proc/loadavg", FileAccess.READ)
	return f.get_line().get_slice(" ", 0) if f != null else "?"


func _shot(view: Array, name: String) -> void:
	_cam.look_at_from_position(view[0], view[1], Vector3.UP)
	_cam.make_current()
	await _frames(45)
	await RenderingServer.frame_post_draw
	_sv().get_texture().get_image().save_png(SHOTS % name)


func _sv() -> SubViewport:
	return _bm.get("_sv")


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func check(what: String, ok: bool, info: String) -> void:
	print("SCHWIMMEN %s %s  %s" % ["OK" if ok else "FEHLER", what, info])
	if not ok:
		_fails += 1


func _modes() -> Node:
	return root.find_child("PlayerModeSwitch", true, false)


## Neontal river from the north bank (flat shore), keyboard then gamepad.
func _walk_scenarios() -> void:
	var modes := _modes()
	modes.call("put", Vector2(-20, -468), PI, 1)
	await _frames(60)
	await _part.call("swim_cycle", self, modes, Vector2(-20, -468), PI, false, "neontal_tasten")
	await _part.call("swim_cycle", self, modes, Vector2(-60, -468), PI, true, "neontal_pad")


## Editor test map (wasserbau_map.gd, ground 2 m): river x = -250 (26 m, level 0.5), shore
## wall at x ≈ -236 (z -380..-320), harbour basin x 200..260 / z -20..20 (lake 0.8) with its
## quay stairs in the middle of the north side, dam lake north of z = 420. In from the edge, out
## by pulling up or up the stairs.
func _editor_scenarios() -> void:
	var modes := _modes()
	var spots := [
		[Vector2(-232, 0), -PI / 2, "editor_fluss"],
		[Vector2(-230, -350), -PI / 2, "editor_mauer"],
		[Vector2(212, 24), PI, "hafenbecken"],
		[Vector2(230, 24), PI, "kaitreppe"],
		[Vector2(-225, 470), -PI / 2, "stausee"],
	]
	for s: Array in spots:
		await _part.call("swim_cycle", self, modes, s[0], s[1], false, s[2], false)
	for z: float in [-10.0, -18.0, -19.5, -20.5, -22.0, -30.0]:
		var m: Object = _query.call("at", Vector2(230, z))
		print(
			"SCHWIMMEN MUENDUNG z=%.0f pegel=%.2f tiefe=%.2f" % [z, m.get("level"), m.get("depth")]
		)
	check(
		"kaitreppe: Treppe bekannt",
		_query.call("near_stairs", Vector3(230, 0, 19)),
		"%s" % _query.get("stairs")
	)


## The car at its start spot (lit street, night) on the old layer 1 and on the mover layer: it
## must look the same, lit and with its shadow.
func _lamp_before_after() -> void:
	var car: Node3D = _modes().get("_drive").get("car")
	if car == null:
		check("laterne: Auto da", false, "")
		return
	var off := Vector3(5.5, 2.2, 4.0)
	for g: Node in car.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).layers = 1
	await _shot_side(car, "laterne_vorher", off)
	load("res://src/world/environment/city_mirror.gd").call("leave_out", car)
	await _shot_side(car, "laterne_nachher", off)


func _shot_side(body: Node3D, name: String, off := Vector3(4.5, 1.6, 1.0)) -> void:
	_cam.make_current()
	for i: int in 30:
		var at := body.global_position
		_cam.look_at_from_position(at + off, at + Vector3(0, 0.3, 0), Vector3.UP)
		await process_frame
	await RenderingServer.frame_post_draw
	_sv().get_texture().get_image().save_png(SHOTS % name)


func _shot_play(body: Node3D, name: String) -> void:
	var cam: Camera3D = body.get("camera")
	cam.make_current()
	await _frames(30)
	await RenderingServer.frame_post_draw
	_sv().get_texture().get_image().save_png(SHOTS % name)
