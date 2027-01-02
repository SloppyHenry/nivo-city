extends SceneTree
## Film of passers-by who fall into the water: a car drives into the people on a quay, they
## splash in, swim to the nearest way out and walk on. Fixed rate, every picture one of the film:
##   godot --path . --fixed-fps 30 --script tools/dev/start.gd --
##     res://tools/dev/abnahme/passanten_wasser_test.gd karte=<folder of a map> [nah=<x>,<z>]
##     [wetter=regen] [bilder=900]
## Looks for the pavement closest to the water (near [code]nah[/code]) by itself. Pictures go to
## .tmp/shots/passanten/. Untyped: the classes load after the start.

const DIR := "res://.tmp/shots/passanten"
## People brought to the spot, and how far back the car starts (m).
const PEOPLE := 5
const RUN_UP := 9.0

var _args := {}
var _cam := Camera3D.new()
var _view: SubViewport
var _modes: Node
var _life: Node
var _water: GDScript
var _look := Vector3.INF
var _dir := DIR


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		_args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	Engine.set_meta(&"weather_forced", str(_args.get("wetter", "klar")))
	if _args.has("karte"):
		var src: Variant = load("res://src/world/maps/map_source.gd")
		src.set("active_dir", ProjectSettings.globalize_path(_args["karte"]))
		src.call("reset")
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	var build: Node = current_scene.get_node("BuildMode")
	while not build.get("roads").store.is_ready():
		await process_frame
	await _frames(60)
	build.get("visuals").overlay.visible = false
	_view = current_scene.get_node("PixelViewport/SubViewport")
	_cam.far = 3000.0
	_cam.fov = 50.0
	_view.get_node("Scene3D").add_child(_cam)
	build.call("enter_play")
	await _frames(200)
	var cut: GDScript = load("res://src/world/environment/ground_cut.gd")
	for i: int in 6000:
		if not (cut.get("current") as Dictionary).is_empty():
			break
		await process_frame
	_modes = root.find_child("PlayerModeSwitch", true, false)
	_water = load("res://src/world/terrain/water/water_query.gd")
	_life = _modes.get("_city")
	var spawner: Node = _life.get("citizens")
	spawner.set("recycle", false)
	var spots := _quays(spawner)
	if spots.is_empty():
		print("PASSANTEN FEHLER kein Gehweg am Wasser")
		quit(1)
		return
	for k: int in spots.size():
		_dir = DIR + "/%d" % k
		await _film(spawner, spots[k])
	print("PASSANTEN FERTIG")
	quit()


## Up to [code]orte[/code] places {node, at, out, r}: pavement on a quay right at open water, with room
## for the car to start, and the way to the water.
func _quays(spawner: Node) -> Array[Dictionary]:
	var graph: Object = spawner.get("_graph")
	var nodes: Array = graph.get("nodes")
	var heights: PackedFloat32Array = graph.get("heights")
	var near := Vector2.INF
	if _args.has("nah"):
		var v: PackedStringArray = str(_args["nah"]).split(",")
		near = Vector2(float(v[0]), float(v[1]))
	var found: Array[Dictionary] = []
	for i: int in nodes.size():
		var at: Vector2 = nodes[i]
		if near != Vector2.INF and at.distance_to(near) > float(_args.get("weit", "250")):
			continue
		var ground: Object = _water.call("at", at)
		if ground.wet() or absf(ground.bed - heights[i]) > 0.8:
			continue
		for k: int in 16:
			var out := Vector2.from_angle(TAU * k / 16)
			for s: int in range(3, 25):
				var r := s * 0.5
				var w: Object = _water.call("at", at + out * r)
				if not w.wet():
					continue
				var high: float = heights[i] - w.level
				if w.depth > 1.5 and high > 0.8 and high < 5.0 and _room(at, out, r, heights[i]):
					found.append({"node": i, "at": at, "out": out, "r": r, "hoch": high})
				break
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.r < b.r)
	var chosen: Array[Dictionary] = []
	for f: Dictionary in found:
		if chosen.all(func(c: Dictionary) -> bool: return c.at.distance_to(f.at) > 60.0):
			print("PASSANTEN Ufer %s" % [f])
			chosen.append(f)
		if chosen.size() >= int(_args.get("orte", "3")):
			break
	return chosen


## Open water for the swimmers and the camera, level dry ground for the car.
func _room(at: Vector2, out: Vector2, r: float, height: float) -> bool:
	var side := Vector2(out.y, -out.x)
	for p: Vector2 in [Vector2(r + 10.0, 0.0), Vector2(r + 5.0, 11.0), Vector2(r + 5.0, -6.0)]:
		if not _water.call("at", at + out * p.x + side * p.y).wet():
			return false
	for back: float in [3.0, 6.0, RUN_UP]:
		var w: Object = _water.call("at", at - out * back)
		if w.wet() or absf(w.bed - height) > 1.0:
			return false
	return true


func _film(spawner: Node, spot: Dictionary) -> void:
	var at: Vector2 = spot.at
	var out: Vector2 = spot.out
	var crowd: Object = spawner.get("crowd")
	var people: Array = spawner.get("citizens")
	var yaw := atan2(out.x, out.y)
	var start := at - out * RUN_UP
	_modes.call("put", start + Vector2(out.y, -out.x) * 2.0, yaw, 1)
	await _frames(20)
	var drive: Node = _modes.get("_drive")
	for old: String in ["own", "parked", "car"]:
		if is_instance_valid(drive.get(old)):
			drive.get(old).queue_free()
		drive.set(old, null)
	drive.set("driving_own", false)
	drive.call("park_own", Color(0.1, 0.5, 0.5), start, yaw)
	await _frames(10)
	_modes.call("_remove_avatar")
	drive.call("resume_own")
	_modes.call("_set_mode", 1, 2)
	await _frames(20)
	var recycler: GDScript = load("res://src/world/citizens/citizen_recycler.gd")
	# Dog owners first, so the film has a dog.
	var cast: Array = []
	for dogs: bool in [true, false]:
		for i: int in people.size():
			if cast.size() < (2 if dogs else PEOPLE) and (people[i].get("dog") != null) == dogs:
				if crowd.call("relocate", i, spot.node):
					recycler.call("_snap", spawner, i)
					cast.append(people[i])
	print("PASSANTEN %d Leute bei %s, Wasser %s" % [cast.size(), at, out])
	var level: float = _water.call("at", at + out * (float(spot.r) + 2.0)).level
	var side := Vector2(out.y, -out.x)
	var eye := at + out * (float(spot.r) + 5.0) + side * 11.0
	_cam.look_at_from_position(Vector3(eye.x, level + 3.4, eye.y), Vector3(at.x, level + 1.0, at.y))
	_cam.make_current()
	await _frames(4)
	var car: Node3D = drive.get("car")
	car.get("physics").set("speed", 12.0)
	Input.action_press("car_forward")
	var codes := {}
	var star: Node3D = null
	var seen := 0
	_look = Vector3.INF
	for i: int in int(_args.get("bilder", "900")):
		if i == 24:
			Input.action_release("car_forward")
		var wet := _swimmers(people, at)
		for c: Node3D in cast + wet:
			var clip: String = c.get("body").get("_v2").get("_current_clip")
			if codes.get(c, "") != clip:
				codes[c] = clip
				print("PASSANTEN bild=%d %s %s ort=%s" % [i, c.name, clip, c.position])
		if not wet.is_empty():
			if star == null or not wet.has(star) and seen < 30:
				star = wet[0]
				seen = 0
			seen += 1
		if star != null:
			var t := star.position + Vector3.UP * 1.0
			_look = t if _look == Vector3.INF else _look.lerp(t, 0.15)
			var eye2 := (
				_look + Vector3(out.x, 0.0, out.y) * 5.0 + Vector3(side.x, 0.0, side.y) * 3.5
			)
			eye2.y = maxf(level + 1.6, _look.y + 0.6)
			_cam.look_at_from_position(eye2, _look)
		await _picture(i)
	for c: Node3D in cast:
		print("PASSANTEN Ende %s nass=%s ort=%s" % [c.name, c.get("swim") != null, c.position])


## Who is in the water near [param at] now.
func _swimmers(people: Array, at: Vector2) -> Array:
	return people.filter(
		func(c: Node3D) -> bool:
			var here := Vector2(c.position.x, c.position.z)
			return c.get("swim") != null and here.distance_to(at) < 60.0
	)


func _picture(i: int) -> void:
	if i == 0:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir))
	await RenderingServer.frame_post_draw
	_view.get_texture().get_image().save_jpg(_dir + "/%04d.jpg" % i, 0.9)
	await process_frame


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
