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
	var spot := _quay(spawner)
	if spot.is_empty():
		print("PASSANTEN FEHLER kein Gehweg am Wasser")
		quit(1)
		return
	await _film(spawner, spot)
	print("PASSANTEN FERTIG")
	quit()


## {node, at, out}: the pavement node closest to open water, and the way there.
func _quay(spawner: Node) -> Dictionary:
	var graph: Object = spawner.get("_graph")
	var nodes: Array = graph.get("nodes")
	var near := Vector2.INF
	if _args.has("nah"):
		var v: PackedStringArray = str(_args["nah"]).split(",")
		near = Vector2(float(v[0]), float(v[1]))
	var found: Array[Dictionary] = []
	for i: int in nodes.size():
		var at: Vector2 = nodes[i]
		if near != Vector2.INF and at.distance_to(near) > float(_args.get("weit", "250")):
			continue
		if _water.call("at", at).wet():
			continue
		for k: int in 16:
			var out := Vector2.from_angle(TAU * k / 16)
			for s: int in range(3, 25):
				var r := s * 0.5
				var w: Object = _water.call("at", at + out * r)
				if w.wet() and w.depth > 1.5 and _water.call("at", at + out * (r + 8.0)).wet():
					found.append({"node": i, "at": at, "out": out, "r": r})
					break
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.r < b.r)
	for f: Dictionary in found.slice(0, 6):
		print("PASSANTEN Ufer %s" % [f])
	return found[0] if not found.is_empty() else {}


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
	# Dog owners first, so the film has a dog.
	var cast: Array = []
	for dogs: bool in [true, false]:
		for i: int in people.size():
			if cast.size() < (2 if dogs else PEOPLE) and (people[i].get("dog") != null) == dogs:
				if crowd.call("relocate", i, spot.node):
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
	for i: int in int(_args.get("bilder", "900")):
		if i == 24:
			Input.action_release("car_forward")
		var middle := Vector3.ZERO
		var n := 0
		for c: Node3D in cast:
			var wet: bool = c.get("swim") != null
			var clip: String = c.get("body").get("_v2").get("_current_clip")
			if codes.get(c, "") != clip:
				codes[c] = clip
				print("PASSANTEN bild=%d %s %s ort=%s" % [i, c.name, clip, c.position])
			if wet:
				middle += c.position
				n += 1
		var t := middle / n if n > 0 else Vector3(at.x, level + 1.0, at.y)
		if _look == Vector3.INF:
			_look = t
		if n > 0 or i < 60:
			_look = _look.lerp(t, 0.06)
		_cam.look_at(_look + Vector3.UP * 0.8)
		await _picture(i)
	for c: Node3D in cast:
		print("PASSANTEN Ende %s nass=%s ort=%s" % [c.name, c.get("swim") != null, c.position])


func _picture(i: int) -> void:
	if i == 0:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	await RenderingServer.frame_post_draw
	_view.get_texture().get_image().save_jpg(DIR + "/%04d.jpg" % i, 0.9)
	await process_frame


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
