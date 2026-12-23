extends SceneTree
## Frame times with full traffic at fixed street places, without vsync: run it before and
## after a change of the vehicle models. Dynamically typed (autoloads).
##   godot --path . --audio-driver Dummy --resolution 1280x720 --script tools/dev/start.gd \
##     -- res://tools/dev/fahrzeuge/fleet_fps.gd [tag=vorher]
## Output: a line "FLOTTENFPS ..." per place and .tmp/shots/flottenfps_<tag>_<place>.png

## Name -> [x, z, yaw (degrees, 0 = north/-z, clockwise)].
const PLACES := {
	"kreuzung": [179.4, 174.2, 0.0],
	"buero": [177.1, 270.1, 270.0],
	"rand": [421.4, -88.5, 180.0],
	"platz": [579.0, 528.0, 180.0],
}
const WARM := 700
const SETTLE := 150
const FRAMES := 400

var _tag := "jetzt"
var _names: Array = PLACES.keys()
var _frame := 0
var _phase := 0
var _last := 0
var _times: Array[float] = []
var _gpu := 0.0
var _cam: Camera3D


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("tag="):
			_tag = arg.trim_prefix("tag=")
	Engine.set_meta(&"weather_forced", "klar")
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	var cfg: Resource = load("res://resources/config/city_config_default.tres")
	cfg.set("max_citizens", 320)
	cfg.set("max_vehicles", 400)
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < WARM:
		return false
	var now := Time.get_ticks_usec()
	if _frame == WARM:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		_cam = Camera3D.new()
		_cam.fov = 75.0
		current_scene.find_child("Scene3D", true, false).add_child(_cam)
		_aim()
	elif _phase > SETTLE:
		_times.append((now - _last) / 1000.0)
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(_rid())
	_last = now
	_phase += 1
	if _times.size() < FRAMES:
		return false
	_report()
	_names.pop_front()
	if _names.is_empty():
		return true
	_aim()
	return false


func _rid() -> RID:
	return _cam.get_viewport().get_viewport_rid()


func _aim() -> void:
	var p: Array = PLACES[_names[0]]
	var modes: Node = current_scene.get_node("PlayerModeSwitch")
	var yaw := -deg_to_rad(float(p[2]))
	modes.put(Vector2(p[0], p[1]), yaw, 1)
	var at: Vector3 = modes.avatar.global_position
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	_cam.position = at - ahead * 5.0 + Vector3.UP * 3.0
	_cam.look_at(_cam.position + ahead)
	_cam.make_current()
	RenderingServer.viewport_set_measure_render_time(_rid(), true)
	_phase = 0
	_gpu = 0.0
	_times.clear()


func _report() -> void:
	var near := 0
	var vehicles: Array = current_scene.find_child("Vehicles", true, false).vehicles
	for v: Node3D in vehicles:
		near += int(v.position.distance_to(_cam.position) < 120.0)
	var img := root.get_texture().get_image()
	img.save_png("res://.tmp/shots/flottenfps_%s_%s.png" % [_tag, _names[0]])
	_times.sort()
	var sum: float = _times.reduce(func(a: float, b: float) -> float: return a + b, 0.0)
	var info := RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	print(
		(
			"FLOTTENFPS %s %s median=%.2fms mittel=%.2fms p95=%.2fms gpu=%.2fms dreiecke=%d autos=%d nah=%d"
			% [
				_tag,
				_names[0],
				_times[FRAMES / 2],
				sum / FRAMES,
				_times[FRAMES * 95 / 100],
				_gpu / FRAMES,
				RenderingServer.get_rendering_info(info),
				vehicles.size(),
				near,
			]
		)
	)
