extends SceneTree
## Films of swimming strokes and waves, and the frame time at the water.
##   godot --path . --fixed-fps 30 --script tools/dev/start.gd -- res://tools/dev/abnahme/schwimmstil_test.gd
##     karte=<folder of a map> ort=<x>,<z>,<yaw in degrees> [wetter=<name>]
##     [stil=0|1] swims past the camera: slow, fast, still (folder stil_<n>); [flossen] fins
##     [brandung=<x>,<y>,<z>,<x>,<y>,<z>] eye and target of a fixed view of the waves
##     [messen] frame time there, without --fixed-fps
## Pictures go to .tmp/shots/schwimmstil/<film>/. Untyped: the classes load after the start.

const DIR := "res://.tmp/shots/schwimmstil/%s"
## Seconds of each part of a swimming film: [keys held, seconds].
const PARTS := [[["move_forward"], 5.0], [["move_forward", "avatar_run"], 5.0], [[], 2.5]]

var _args := {}
var _modes: Node
var _cam := Camera3D.new()
var _view: SubViewport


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
	# The water of the city gives way to the sea of the map only with the fine terrain.
	var cut: GDScript = load("res://src/world/environment/ground_cut.gd")
	for i: int in 6000:
		if not (cut.get("current") as Dictionary).is_empty():
			break
		await process_frame
	_modes = root.find_child("PlayerModeSwitch", true, false)
	var v: PackedStringArray = str(_args.get("ort", "0,-515,90")).split(",")
	var at := Vector2(float(v[0]), float(v[1]))
	_modes.call("put", at, deg_to_rad(float(v[2])), 1)
	await _frames(120)
	if _args.has("stil"):
		await _swim(deg_to_rad(float(v[2])))
	if _args.has("brandung"):
		await _surf()
	if _args.has("messen"):
		await _measure()
	print("STIL FERTIG")
	quit()


func _swim(yaw: float) -> void:
	var style := int(str(_args["stil"]))
	(load("res://src/avatar/swim_motion.gd") as GDScript).set("style", style)
	var film := "stil_%d" % style
	var a: Node3D = _modes.get("avatar")
	if _args.has("flossen"):
		film += "_flossen"
		a.get("body").config.accessories.append("flossen")
		a.get("body").call("apply", a.get("body").config)
	a.get("camera").set("yaw", yaw)
	_cam.make_current()
	for k: int in 300:  # put into the water it starts at the bed
		if int(a.get("swim").get("posture")) == 2:
			break
		await process_frame
	await _frames(45)
	var i := 0
	for part: Array in PARTS:
		for key: String in part[0]:
			Input.action_press(key)
		for k: int in int(float(part[1]) * 30.0):
			_beside(a, yaw)
			if k % 30 == 0:
				var clip: Variant = a.get("pose").get("clip")
				print("STIL %s bild=%d ort=%s clip=%s" % [film, i, a.position, clip])
			await _picture(film, i)
			i += 1
		for key: String in part[0]:
			Input.action_release(key)


## The camera goes along, obliquely ahead of the swimmer and low over the water.
func _beside(a: Node3D, yaw: float) -> void:
	var ahead := Vector3(sin(yaw), 0.0, cos(yaw))
	var left := Vector3(cos(yaw), 0.0, -sin(yaw))
	var at := a.position + Vector3.UP * 0.9
	_cam.look_at_from_position(at + left * 2.7 + ahead * 0.9 + Vector3.UP * 1.15, at)


func _surf() -> void:
	_eye()
	await _frames(150)
	for i: int in 150:
		await _picture("brandung", i)


func _eye() -> void:
	var v: PackedStringArray = str(_args["brandung"]).split(",")
	var from := Vector3(float(v[0]), float(v[1]), float(v[2]))
	_cam.look_at_from_position(from, Vector3(float(v[3]), float(v[4]), float(v[5])))
	_cam.make_current()


## Frame time of the same view with and without the wind's waves in the field (if it has them).
func _measure() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var rid := _view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var field: Object = null
	for n: Node in root.find_children("*", "Node", true, false):
		if n.get_script() != null and n.get_script().get_global_name() == &"WaveField":
			field = n
	for round: int in 4:
		if field != null and field.get("chop") != null:
			field.set("chop", round % 2 == 0)
		await _frames(360)
		var gpu := 0.0
		var steps: int = field.get("steps") if field != null else 0
		var t0 := Time.get_ticks_usec()
		for i: int in 300:
			await process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		var ms := (Time.get_ticks_usec() - t0) / 300000.0
		steps = (int(field.get("steps")) if field != null else 0) - steps
		print(
			(
				"STIL MESSEN runde=%d wind_im_feld=%s bild_ms=%.2f gpu_ms=%.2f schritte=%d"
				% [round, round % 2 == 0, ms, gpu / 300.0, steps]
			)
		)


func _picture(film: String, i: int) -> void:
	if i == 0:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR % film))
	await RenderingServer.frame_post_draw
	_view.get_texture().get_image().save_jpg((DIR % film) + "/%03d.jpg" % i, 0.9)
	await process_frame


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
