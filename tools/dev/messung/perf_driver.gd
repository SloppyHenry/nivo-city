extends SceneTree
## Measures draw calls, objects and FPS of the world after 5 s of runtime.
## User arguments: "raw" (measure without VSync), optional pose name:yaw:pitch:dist:tx:ty:tz,
## optional "off:<name>", which shuts a system down before the measurement (see OFF_NODES),
## optional "noshadow" (moonlight shadows off – only for profiling),
## optional "stage:<n>" (view level 0=near, 1=mid, 2=far before the measurement),
## optional "pop:<citizens>:<vehicles>" (set max_citizens/max_vehicles of the
## cached city configuration before loading the world).

var _frames: int = 0
var _t0: int = 0
var _pose: PackedStringArray = []
var _raw: bool = false
var _off: PackedStringArray = []
## Population preset pop:C:V: -1 = unchanged.
var _pop: Vector2i = Vector2i(-1, -1)
var _no_shadow: bool = false
var _no_post: bool = false
## View level before the measurement: -1 = as set, 0..2 = preset.
var _stage: int = -1
## Number of phase changes during the measurement.
var _phase_changes: int = 0
## Sums of the measured render times (CPU and GPU side) over the measurement.
var _gpu_sum: float = 0.0
var _rcpu_sum: float = 0.0

## Arguments for the measurement: "noshadow" (moonlight shadows off), "nopost"
## (glow, SSAO, SSR and volumetric fog off). Both only for profiling.
const POST_FLAGS: Array[StringName] = [
	&"glow_enabled",
	&"ssao_enabled",
	&"ssr_enabled",
	&"volumetric_fog_enabled",
	&"fog_enabled",
]

## Argument off:<name> -> node name in the tree (children of CityLife or Scene3D).
const OFF_NODES: Dictionary = {
	"citizens": "Citizens",
	"vehicles": "Vehicles",
	"lamps": "StreetLamps",
	"lights": "LightBudget",
	"traffic": "TrafficLightController",
	"signals": "TrafficLights",
	"furniture": "StreetFurniture",
	"buildings": "Buildings",
	"streets": "Streets",
	"ground": "Umgebung",
	"wheels": "VehicleWheels",
	"parked": "ParkedCars",
}


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.begins_with("off:"):
			_off.append(arg.trim_prefix("off:"))
		elif arg.begins_with("hide:"):
			_off.append("hide_" + arg.trim_prefix("hide:"))
		elif arg == "raw":
			_raw = true
		elif arg == "noshadow":
			_no_shadow = true
		elif arg == "nopost":
			_no_post = true
		elif arg.begins_with("stage:"):
			_stage = int(arg.trim_prefix("stage:"))
		elif arg.begins_with("pop:"):
			var parts: PackedStringArray = arg.trim_prefix("pop:").split(":")
			if parts.size() == 2:
				_pop = Vector2i(int(parts[0]), int(parts[1]))
		elif arg.contains(":"):
			_pose = arg.split(":")
	if _stage >= 0:
		_stage = clampi(_stage, 0, 2)
	if _pop.x >= 0:
		# Resource cache: world.tscn loads the same instance and builds the city with these values.
		var cfg: Resource = load("res://resources/config/city_config_default.tres")
		cfg.set("max_citizens", _pop.x)
		cfg.set("max_vehicles", _pop.y)
		print("POP ", _pop.x, " ", _pop.y)
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1 and _raw:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _frames == 2 and _stage >= 0:
		var settings: Node = root.get_node("Settings")
		var data: Object = settings.get("data")
		data.get("graphics").set("view_distance", _stage)
		print("STAGE ", _stage)
	if _frames == 60:
		_disable_systems()
		_disable_shadows()
		_disable_post()
		_count_phase_changes()
		if _pose.size() == 7:
			var cam: Camera3D = current_scene.find_child("Camera3D", true, false) as Camera3D
			cam.set("yaw", float(_pose[1]))
			cam.set("pitch", float(_pose[2]))
			cam.set("distance", float(_pose[3]))
			cam.set("target", Vector3(float(_pose[4]), float(_pose[5]), float(_pose[6])))
			cam.set("_idle", -1000.0)
			if cam.has_method("apply_settings"):
				cam.call("apply_settings")
	if _frames == 100:
		RenderingServer.viewport_set_measure_render_time(_rid(), true)
	if _frames == 120:
		_t0 = Time.get_ticks_msec()
	if _frames > 120:
		_gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(_rid())
		_rcpu_sum += RenderingServer.viewport_get_measured_render_time_cpu(_rid())
	if _frames == 420:
		_report(float(Time.get_ticks_msec() - _t0) / 300.0, _sv(current_scene))
		return true
	return false


## Prints runtime, draw calls of the viewports and the Godot monitors.
func _report(ms: float, sv: SubViewport) -> void:
	var rid: RID = sv.get_viewport_rid() if sv != null else root.get_viewport_rid()
	var dc: int = RenderingServer.viewport_get_render_info(
		rid,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	)
	var shadow: int = RenderingServer.viewport_get_render_info(
		rid,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	)
	var cpu: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var total: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var objects: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	print("SHADOW drawcalls=%d" % shadow)
	print("RENDER gpu=%.2fms cpu=%.2fms" % [_gpu_sum / 300.0, _rcpu_sum / 300.0])
	print("SV ", sv)
	print("PHASEN wechsel=%d wahrend %.2f ms" % [_phase_changes, ms * 300.0])
	print(
		(
			"PERF raw=%s ms/frame=%.2f fps=%.1f drawcalls=%d off=%s"
			% [str(_raw), ms, 1000.0 / ms, dc, ",".join(_off)]
		)
	)
	print(
		(
			"MON calls=%d primitives=%d objects=%d cpu_monitor_accumulated=%.2fms"
			% [total, prims, objects, cpu]
		)
	)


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


## Counts phase changes, because every change resets all signal lamps.
func _count_phase_changes() -> void:
	var controller: Node = current_scene.find_child("TrafficLightController", true, false)
	if controller == null:
		return
	controller.phase_changed.connect(_on_phase)


func _on_phase(_intersection: int) -> void:
	_phase_changes += 1


## off:<name> shuts a system down and hides it; hide:<name> only hides it.
func _disable_systems() -> void:
	for off_name: String in _off:
		var key: String = (
			off_name.trim_prefix("hide_") if off_name.begins_with("hide_") else off_name
		)
		var node_name: String = OFF_NODES.get(key, "")
		if node_name.is_empty():
			print("OFF unbekannt: ", off_name)
			continue
		var node: Node = current_scene.find_child(node_name, true, false)
		if node == null:
			print("OFF nicht gefunden: ", off_name)
			continue
		if off_name.begins_with("hide_"):
			node.visible = false
		else:
			node.process_mode = Node.PROCESS_MODE_DISABLED
			if node is Node3D:
				(node as Node3D).visible = false
		print("OFF ", off_name)


func _rid() -> RID:
	var sv: SubViewport = _sv(current_scene)
	return sv.get_viewport_rid() if sv != null else root.get_viewport_rid()


func _sv(n: Node) -> SubViewport:
	if n is SubViewport:
		return n as SubViewport
	for c: Node in n.get_children():
		var r: SubViewport = _sv(c)
		if r != null:
			return r
	return null
