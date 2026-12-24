extends SceneTree
## Pictures of tuned cars on a street of the real city at night, without traffic.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd \
##     -- res://tools/tuning/strasse_bilder.gd <jobs.json> <out folder>
## Jobs: [{"name", "autos": [plan, …], "auge": [x, y, z], "ziel": [x, y, z], "reihe": 3.0,
## "drehung": degrees}]; the cars stand side by side `reihe` m apart, +z of the camera values
## points to the front of the first car. With "messen": <frames> the job also prints its median
## time per frame and on the graphics card, without vsync.

const PLACE := Vector2(177.1, 270.1)
const YAW := 270.0
const WARM := 500
const SETTLE := 50

var _jobs: Array = []
var _out := "res://.tmp/strasse"
var _frame := 0
var _cam: Camera3D
var _cars: Node3D
var _next := WARM
var _times: Array[float] = []
var _gpu: Array[float] = []
var _last := 0


func _initialize() -> void:
	var args: Array[String] = []
	for arg: String in OS.get_cmdline_user_args():
		if not arg.ends_with(".gd"):
			args.append(arg)
	_jobs = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if args.size() > 1:
		_out = args[1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	Engine.set_meta(&"weather_forced", "klar")
	var cfg: Resource = load("res://resources/config/city_config_default.tres")
	cfg.set("max_citizens", 0)
	cfg.set("max_vehicles", 1)
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame % 100 == 0:
		print("STRASSE Bild %d nach %d s" % [_frame, Time.get_ticks_msec() / 1000])
	if _frame < _next:
		return false
	if _cam == null:
		_enter()
	elif int(_jobs[0].get("messen", 0)) > 0 and not _measured():
		return false
	elif not _jobs.is_empty():
		var image := root.get_texture().get_image()
		image.save_png("%s/%s.png" % [_out, _jobs[0]["name"]])
		print("BILD ", _jobs[0]["name"])
		_jobs.pop_front()
	if _jobs.is_empty():
		return true
	_show(_jobs[0])
	_next = _frame + SETTLE
	return false


func _enter() -> void:
	var modes: Node = current_scene.get_node("PlayerModeSwitch")
	modes.call("put", PLACE, -deg_to_rad(YAW), 1)
	var stage := current_scene.find_child("Scene3D", true, false)
	_cars = Node3D.new()
	stage.add_child(_cars)
	_cars.position = modes.get("avatar").global_position
	_cars.rotation.y = -deg_to_rad(YAW)
	modes.get("avatar").visible = false
	var traffic: Node3D = current_scene.find_child("Vehicles", true, false)
	traffic.process_mode = Node.PROCESS_MODE_DISABLED
	traffic.visible = false
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cars.add_child(_cam)
	var hud := root.find_child("Hud", true, false)
	var shown: Array[Node] = []
	if hud != null:
		shown = hud.get_children()
	for c: Node in shown:
		if c is CanvasItem:
			(c as CanvasItem).visible = false


func _show(job: Dictionary) -> void:
	for c: Node in _cars.get_children():
		if c != _cam:
			c.queue_free()
	var plans: Array = job["autos"]
	for i: int in plans.size():
		var car := Node3D.new()
		_cars.add_child(car)
		car.position.x = i * float(job.get("reihe", 3.0))
		car.rotation.y = deg_to_rad(float(job.get("drehung", 0.0)))
		var model: RefCounted = load("res://src/player/player_car_model.gd").new()
		car.set_meta(&"model", model)
		var rules: GDScript = load("res://src/game/tuning/tuning_rules.gd")
		var plan: Dictionary = rules.call("sanitize", plans[i])
		model.call("build", car, Color.RED, rules.call("car_type", plan))
		model.call("show_plan", plan)
	var eye: Array = job["auge"]
	var aim: Array = job["ziel"]
	_cam.position = Vector3(eye[0], eye[1], eye[2])
	_cam.look_at(_cars.to_global(Vector3(aim[0], aim[1], aim[2])))
	_cam.make_current()


## Collects one frame of a measured job; true once all are there and printed.
func _measured() -> bool:
	var now := Time.get_ticks_usec()
	var view := _cam.get_viewport().get_viewport_rid()
	if _last == 0:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		RenderingServer.viewport_set_measure_render_time(view, true)
	else:
		_times.append((now - _last) / 1000.0)
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
	_last = now
	if _times.size() < int(_jobs[0]["messen"]):
		return false
	_times.sort()
	_gpu.sort()
	var middle := _times.size() / 2
	print(
		(
			"MESSUNG %s Bild %.2f ms, p95 %.2f ms, Grafikkarte %.2f ms"
			% [_jobs[0]["name"], _times[middle], _times[_times.size() * 95 / 100], _gpu[middle]]
		)
	)
	_times.clear()
	_gpu.clear()
	_last = 0
	return true
