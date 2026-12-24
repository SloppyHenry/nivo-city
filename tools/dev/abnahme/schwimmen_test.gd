extends SceneTree
## Acceptance pictures of living water (swimming, diving, cars in the water), night, play mode.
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
## `spiegel_alt`: the water's mirror pictures see moving things again (as on main before).
var _pre := ""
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
	if _args.has("auto"):
		await _car_scenario()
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


## Drives the own car into the river; it must stall, sink, let the player out and come back.
func _car_scenario() -> void:
	var modes := _modes()
	var drive: Object = modes.get("_drive")
	if drive.get("car") == null:
		check("auto: Spielmodus startet im Auto", false, "")
		return
	modes.call("put", Vector2(40, -466), PI, 2)
	await _frames(60)
	var car: Node3D = drive.get("car")
	var water: Object = car.get("water")
	if _args.has("spiegel_alt"):
		_pre = "alt_"
		for m: Node in root.get_tree().get_nodes_in_group(&"city_mirror"):
			for c: Camera3D in m.get("_cams"):
				c.set_cull_mask_value(CityMirror.MOVER_LAYER, true)
	Input.action_press("car_forward")
	for i: int in 360:
		await process_frame
		if int(water.get("state")) != 0:
			break
	Input.action_release("car_forward")
	check("auto: Motor aus im Tiefen", int(water.get("state")) != 0, "y=%.2f" % car.position.y)
	var back := [false]
	water.connect("returned", func(_at: Vector2) -> void: back[0] = true)
	await _car_sinks(car, water)
	for i: int in 900:
		await process_frame
		if back[0]:
			break
	check("auto: steht wieder an der Straße", back[0], "%s" % car.position)
	check("auto: Spieler schwimmt", int(modes.get("mode")) == 1, "")
	await _frames(60)
	for st: Node in root.find_children("PommesbudeStand", "Node3D", true, false):
		var at: Object = _query.call("at", (st as Node3D).global_position)
		check("auto: Pommesbude an Land", not at.call("wet"), "%s" % (st as Node3D).global_position)
	for w: Node in root.find_children("Wasser", "Node", true, false):
		var c := w.get_parent() as Node3D
		var s: Object = _query.call("at", c.position)
		var deep: bool = s.call("wet") and float(s.get("depth")) > 0.8
		var road: Object = c.get("road")
		var ry: float = (
			road.call("height_at", c.position.x, c.position.z, c.position.y) if road else NAN
		)
		var info := (
			"%s tiefe=%.2f strasse=%.2f geparkt=%s"
			% [
				c.position,
				s.get("depth"),
				ry,
				c.call("is_parked") if c.has_method("is_parked") else "-"
			]
		)
		check("auto: %s steht nicht im Wasser" % c.name, not deep, info)


## Follows the sinking car: trace of height and state, pictures floating, half sunk, almost gone.
func _car_sinks(car: Node3D, water: Object) -> void:
	var todo := {"auto_treibt": 0.4, "auto_halb": 1.05, "auto_fast_weg": 1.3}
	var lo := INF
	var hi := -INF
	for m: Node in car.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = (m as MeshInstance3D).global_transform * (m as MeshInstance3D).get_aabb()
		lo = minf(lo, box.position.y)
		hi = maxf(hi, box.end.y)
	print(
		(
			"SCHWIMMEN AUTO hoehe unten=%.2f oben=%.2f ueber_ursprung"
			% [lo - car.position.y, hi - car.position.y]
		)
	)
	for i: int in 1500:
		var under: float = float(water.get("water").get("level")) - car.position.y
		if i % 30 == 0:
			print(
				(
					"SCHWIMMEN AUTO t=%d y=%.2f unter=%.2f zustand=%d neigung=%.2f"
					% [i, car.position.y, under, water.get("state"), car.rotation.x]
				)
			)
		for name: String in todo.keys():
			if under >= todo[name] and int(water.get("state")) != 0:
				todo.erase(name)
				await _shot_side(car, _pre + name, Vector3(6, 2.6, 2.5))
				if name == "auto_treibt":
					await _mirror_pictures()
				break
		if todo.is_empty() or int(water.get("state")) == 2:
			return
		await process_frame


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


## Forces new mirror pictures of the water with the car right there and saves all four.
func _mirror_pictures() -> void:
	for m: Node in root.get_tree().get_nodes_in_group(&"city_mirror"):
		m.call("renew")
		await _frames(12)
		var views: Array = m.get("_views")
		for i: int in views.size():
			var img: Image = (views[i] as SubViewport).get_texture().get_image()
			img.save_png(SHOTS % ("%sspiegel_%d" % [_pre, i]))
		print("SCHWIMMEN SPIEGEL %s bilder=%d" % [_pre, views.size()])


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
