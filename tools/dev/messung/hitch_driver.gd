extends SceneTree
## Hitch driver: play fixed routes (camera
## position over the elapsed wall-clock time) and record every frame time with
## Time.get_ticks_usec(). One HITCH line (ms) per route + CSV
## .tmp/hitch/<route>_<n>.csv (one line per frame). Arguments like
## perf_driver.gd (raw, off:, hide:, noshadow, nopost, stage:) plus route:<name>
## (repeatable, default "still"), all, run:<n>, sec:<s> (smoke test only).

const HitchStats := preload("res://tools/dev/messung/hitch_stats.gd")
const HitchRoutes := preload("res://tools/dev/messung/hitch_routes.gd")

## Directory of the raw CSVs.
const CSV_DIR := ".tmp/hitch/"
## Frames after the scene change before recording starts (let the world build up).
const WARMUP_FRAMES := 60

## Argument off:<name> -> node name in the tree (like perf_driver.gd).
const OFF_NODES: Dictionary = {
	"citizens": "Citizens",
	"vehicles": "Vehicles",
	"lamps": "StreetLamps",
	"lights": "LightBudget",
	"traffic": "TrafficLightController",
	"signals": "TrafficLights",
	"furniture": "StreetFurniture",
	"signs": "NeonSigns",
	"buildings": "Buildings",
}

## Post-processing flags for "nopost" (like perf_driver.gd).
const POST_FLAGS: Array[StringName] = [
	&"glow_enabled",
	&"ssao_enabled",
	&"ssr_enabled",
	&"volumetric_fog_enabled",
	&"fog_enabled",
]

var _frames: int = 0
var _raw: bool = false
var _off: PackedStringArray = []
var _no_shadow: bool = false
var _no_post: bool = false
var _stage: int = -1
var _routes: PackedStringArray = []
var _run_base: int = 0
var _sec_override: float = -1.0
var _route_i: int = 0
var _route_start_usec: int = 0
var _last_tick: int = 0
var _stats: RefCounted = null
var _csv_rows: PackedStringArray = []
## DebugCamera as a Node (dynamic: autoload types don't compile in -s mode).
var _cam: Node = null
## Player car of the route "auto" and current waypoint index.
var _car: Node = null
var _wi: int = 0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for arg: String in args:
		if arg == "raw":
			_raw = true
		elif arg == "all":
			for route: String in HitchRoutes.route_names():
				_routes.append(route)
		elif arg.begins_with("route:"):
			_routes.append(arg.trim_prefix("route:"))
		elif arg.begins_with("run:"):
			_run_base = int(arg.trim_prefix("run:"))
		elif arg.begins_with("sec:"):
			_sec_override = float(arg.trim_prefix("sec:"))
		elif arg.begins_with("off:"):
			_off.append(arg.trim_prefix("off:"))
		elif arg.begins_with("hide:"):
			_off.append("hide_" + arg.trim_prefix("hide:"))
		elif arg == "noshadow":
			_no_shadow = true
		elif arg == "nopost":
			_no_post = true
		elif arg.begins_with("stage:"):
			_stage = clampi(int(arg.trim_prefix("stage:")), 0, 2)
	if _routes.is_empty():
		_routes.append("still")
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1 and _raw:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _frames == WARMUP_FRAMES:
		_setup_world()
	if _frames < WARMUP_FRAMES:
		return false
	return _tick_route()


## Applies off/hide/noshadow/nopost/stage and fetches the camera.
func _setup_world() -> void:
	_disable_systems()
	_disable_shadows()
	_disable_post()
	if _stage >= 0:
		var settings: Node = root.get_node("Settings")
		var data: Object = settings.get("data")
		data.get("graphics").set("view_distance", _stage)
		print("STAGE ", _stage)
	_cam = current_scene.find_child("Camera3D", true, false)


## One frame of the running route: record frame time, set pose, check the end.
func _tick_route() -> bool:
	var now := Time.get_ticks_usec()
	if _stats == null:
		_start_route(now)
	if _last_tick > 0:
		var usec := now - _last_tick
		_stats.call("add", usec)
		_csv_rows.append("%d,%d" % [_stats.call("count") - 1, usec])
	_last_tick = now
	var elapsed := (now - _route_start_usec) / 1000000.0
	var route: String = _routes[_route_i]
	if HitchRoutes.is_auto(route):
		_wi = HitchRoutes.auto_pilot(_car, _wi)
	else:
		_apply_pose(route, elapsed)
	if elapsed >= _route_seconds(route):
		_finish_route()
		_route_i += 1
		if _route_i >= _routes.size():
			return true
	return false


## Starts the next route: reset recording, note the start time, spawn the car.
func _start_route(now: int) -> void:
	_route_start_usec = now
	_last_tick = 0
	_stats = HitchStats.new()
	_csv_rows.clear()
	var route: String = _routes[_route_i]
	print("ROUTE start=%s sec=%.1f" % [route, _route_seconds(route)])
	if HitchRoutes.is_auto(route):
		_car = HitchRoutes.auto_spawn(current_scene)
		_wi = 0


## Ends the running route: write CSV, HITCH line, TOP5, release the car.
func _finish_route() -> void:
	var route: String = _routes[_route_i]
	_write_csv(route, _run_base + _route_i)
	_print_hitch(route)
	_print_top5(route)
	if HitchRoutes.is_auto(route):
		HitchRoutes.auto_release(current_scene)
		_car = null
		_wi = 0
	_stats = null
	_csv_rows.clear()


## Duration of the route in seconds; the sec: override beats the route constant.
func _route_seconds(route: String) -> float:
	if _sec_override >= 0.0:
		return _sec_override
	return HitchRoutes.seconds(route)


## Sets the camera to the pose of the route at time [t] (also _cur_*, no damping).
func _apply_pose(route: String, t: float) -> void:
	if _cam == null:
		return
	var pose: Array = HitchRoutes.pose(route, t, _route_seconds(route))
	var names: Array[StringName] = [
		&"target",
		&"yaw",
		&"pitch",
		&"distance",
		&"_idle",
		&"_cur_target",
		&"_cur_yaw",
		&"_cur_pitch",
		&"_cur_distance",
	]
	var values: Array = [
		pose[0], pose[1], pose[2], pose[3], -1000.0, pose[0], pose[1], pose[2], pose[3]
	]
	for i: int in names.size():
		_cam.set(names[i], values[i])


## Prints the 5 nodes with the highest build_usec_max of the route.
func _print_top5(route: String) -> void:
	var found: Array = []
	_collect_builders(current_scene, found)
	found.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	var count: int = mini(5, found.size())
	for rank: int in count:
		var e: Array = found[rank]
		print(
			(
				"TOP route=%s rank=%d node=%s max_usec=%d last_usec=%d path=%s"
				% [route, rank + 1, e[0], e[1], e[2], e[3]]
			)
		)


## Recursively collects all nodes with build_usec_max: [name, max, last, path].
func _collect_builders(node: Node, found: Array) -> void:
	if node.get("build_usec_max") is int:
		found.append(
			[
				node.name,
				node.get("build_usec_max"),
				node.get("build_usec_last"),
				str(node.get_path())
			]
		)
	for child: Node in node.get_children():
		_collect_builders(child, found)


## Writes the recorded frames as CSV (one line per frame: <frame>,<usec>).
func _write_csv(route: String, n: int) -> void:
	DirAccess.make_dir_recursive_absolute(CSV_DIR)
	var path := "%s%s_%d.csv" % [CSV_DIR, route, n]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("CSV nicht schreibbar: " + path)
		return
	for row: String in _csv_rows:
		file.store_line(row)
	file.close()
	print("CSV %s rows=%d" % [path, _csv_rows.size()])


## Prints the HITCH line of the running route (all times in ms).
func _print_hitch(route: String) -> void:
	var fmt := (
		"HITCH route=%s frames=%d avg=%.2f p50=%.2f p95=%.2f p99=%.2f max=%.2f"
		+ (" over25=%d over50=%d vsync16=%.1f%%")
	)
	var args: Array = [
		route,
		_stats.call("count"),
		_stats.call("avg_usec") / 1000.0,
		_stats.call("percentile_usec", 50.0) / 1000.0,
		_stats.call("percentile_usec", 95.0) / 1000.0,
		_stats.call("percentile_usec", 99.0) / 1000.0,
		_stats.call("max_usec") / 1000.0,
		_stats.call("over_usec", HitchStats.HITCH_USEC),
		_stats.call("over_usec", HitchStats.SPIKE_USEC),
		_stats.call("vsync16_share"),
	]
	print(fmt % args)


## Shuts down the systems named by off:<name>; hide:<name> hides them.
func _disable_systems() -> void:
	for off_name: String in _off:
		var hide := off_name.begins_with("hide_")
		var key := off_name.trim_prefix("hide_") if hide else off_name
		var node_name: String = OFF_NODES.get(key, "")
		var node: Node = (
			current_scene.find_child(node_name, true, false) if not node_name.is_empty() else null
		)
		if node == null:
			print("OFF nicht gefunden: ", off_name)
			continue
		if hide:
			node.visible = false
		else:
			node.process_mode = Node.PROCESS_MODE_DISABLED
		print("OFF ", off_name)


## Shadows off when "noshadow" is set (for measuring only).
func _disable_shadows() -> void:
	if not _no_shadow:
		return
	var env: Node = current_scene.find_child("NightEnvironment", true, false)
	var moon: Node = env.find_child("MoonLight", true, false)
	moon.set("shadow_enabled", false)
	print("NOSHADOW")


## Post-processing off when "nopost" is set (for measuring only).
func _disable_post() -> void:
	if not _no_post:
		return
	var env: Node = current_scene.find_child("NightEnvironment", true, false)
	var post: Environment = env.get("environment")
	for flag: StringName in POST_FLAGS:
		post.set(flag, false)
	print("NOPOST")
