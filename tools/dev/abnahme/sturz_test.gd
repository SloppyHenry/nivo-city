extends SceneTree
## Films of falling into the water: a car over the quay (from the side and with the play camera,
## then getting out), a figure off the quay and head first. Every picture of the window is one
## of a film, so run it with a fixed rate:
##   godot --path . --fixed-fps 30 --script tools/dev/start.gd -- res://tools/dev/abnahme/sturz_test.gd
##     karte=<folder of a map> kai=<x>,<z>,<yaw in degrees towards the water> [auto] [spiel]
##     [figur] [stelle=<x>,<y>,<z>]
## Pictures go to .tmp/shots/sturz/<film>/. Untyped: the classes load after the start.

const DIR := "res://.tmp/shots/sturz/%s"

var _args := {}
var _modes: Node
var _cam := Camera3D.new()
var _view: SubViewport
var _edge := Vector2.ZERO
var _yaw := 0.0
var _looked := Vector3.INF


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		_args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	Engine.set_meta(&"weather_forced", "klar")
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
	_cam.fov = 55.0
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
	var kai: PackedStringArray = str(_args.get("kai", "0,0,0")).split(",")
	_edge = Vector2(float(kai[0]), float(kai[1]))
	_yaw = deg_to_rad(float(kai[2]))
	if _args.has("stelle"):
		await _spot()
	if _args.has("figur"):
		await _figure("figur_platsch", false)
		await _figure("figur_kopfsprung", true)
	# Last: right after the start the game still parks the own car itself.
	if _args.has("auto"):
		await _car("auto_seite", false)
	if _args.has("spiel"):
		await _car("auto_spiel", true)
	print("STURZ FERTIG")
	quit()


func _ahead(m: float) -> Vector2:
	return _edge + Vector2(sin(_yaw), cos(_yaw)) * m


## The camera over the water beside the way, [param out] m from the quay.
func _side(out: float, beside: float, up: float) -> void:
	var c := _ahead(out)
	var s := Vector2(cos(_yaw), -sin(_yaw)) * beside
	var t := _ahead(out * 0.55)
	_cam.look_at_from_position(Vector3(c.x + s.x, up, c.y + s.y), Vector3(t.x, 0.6, t.y))
	_cam.make_current()


func _follow(at: Vector3) -> void:
	var t := Vector3(at.x, maxf(at.y, -0.6), at.z)
	_cam.look_at(_looked.lerp(t, 0.2) if _looked != Vector3.INF else t)
	_looked = _looked.lerp(t, 0.2) if _looked != Vector3.INF else t


func _car(film: String, play: bool) -> void:
	var start := _ahead(-8.0)
	var beside := start + Vector2(cos(_yaw), -sin(_yaw)) * 2.0
	_modes.call("put", beside, _yaw, 1)
	await _frames(20)
	var drive: Node = _modes.get("_drive")
	for old: String in ["own", "parked", "car"]:
		if is_instance_valid(drive.get(old)):
			drive.get(old).queue_free()
		drive.set(old, null)
	drive.set("driving_own", false)
	drive.call("park_own", Color(0.1, 0.5, 0.5), start, _yaw)
	await _frames(10)
	print("STURZ %s eigenes=%s" % [film, drive.get("own").position])
	_modes.call("_remove_avatar")
	drive.call("resume_own")
	_modes.call("_set_mode", 1, 2)
	await _frames(20)
	var car: Node3D = drive.get("car")
	if car == null:
		print("STURZ FEHLER kein Auto")
		return
	_side(6.5, 9.0, 2.6)
	if play:
		(car.get("camera") as Camera3D).make_current()
	car.get("physics").set("speed", 9.0)
	Input.action_press("car_forward")
	var water: Object = car.get("water")
	var out := -1
	for i: int in 480:
		var p: Object = water.get("plunge")
		if p != null:
			Input.action_release("car_forward")
			if i % 15 == 0:
				print(
					(
						"STURZ %s bild=%d phase=%d y=%.2f drehung=%s voll=%.2f licht=%s"
						% [film, i, p.phase, p.position.y, p.turn, p.flood, p.lit]
					)
				)
			if play and out < 0 and p.wet_time > 3.5:
				out = i
				_modes.call("leave_car")
				await _frames(1)
				(_modes.get("avatar").get("camera") as Camera3D).make_current()
		elif i == 120:
			print("STURZ FEHLER Auto faellt nicht: %s" % car.position)
		if not play:
			_follow(car.position)
		await _picture(film, i)
	Input.action_release("car_forward")


func _figure(film: String, header: bool) -> void:
	_modes.call("put", _ahead(-5.0), _yaw, 1)
	await _frames(40)
	var a: Node3D = _modes.get("avatar")
	a.get("camera").set("yaw", _yaw)
	_side(3.2, 4.6, 1.4)
	Input.action_press("avatar_run")
	Input.action_press("move_forward")
	var jumped := false
	var last := -1
	for i: int in 240:
		var swim: Object = a.get("swim")
		var gone: float = (Vector2(a.position.x, a.position.z) - _edge).dot(
			Vector2(sin(_yaw), cos(_yaw))
		)
		if header and not jumped and gone > -0.9:
			jumped = true
			a.call("try_jump")
		if int(swim.get("posture")) != last:
			last = int(swim.get("posture"))
			print("STURZ %s bild=%d haltung=%d ort=%s" % [film, i, last, a.position])
		_follow(a.position + Vector3.UP * 0.9)
		if last > 1:
			Input.action_release("avatar_run")
			Input.action_release("move_forward")
		await _picture(film, i)
	Input.action_release("avatar_run")
	Input.action_release("move_forward")


## Views all around from a place, for something odd reported there.
func _spot() -> void:
	var v: PackedStringArray = str(_args["stelle"]).split(",")
	var at := Vector3(float(v[0]), float(v[1]), float(v[2]))
	_modes.call("put", Vector2(at.x, at.z), 0.0, 1)
	await _frames(90)
	_cam.make_current()
	for i: int in 8:
		var d := Vector3(sin(i * PI / 4), -0.12, cos(i * PI / 4))
		_cam.look_at_from_position(at, at + d)
		await _frames(6)
		await _picture("stelle", i)
	_cam.look_at_from_position(at + Vector3(-25, 30, 0), at)
	await _frames(6)
	await _picture("stelle", 8)
	(_modes.get("avatar").get("camera") as Camera3D).make_current()
	await _frames(10)
	await _picture("stelle", 9)


func _picture(film: String, i: int) -> void:
	if i == 0:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR % film))
	await RenderingServer.frame_post_draw
	_view.get_texture().get_image().save_jpg((DIR % film) + "/%03d.jpg" % i, 0.9)
	await process_frame


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame
