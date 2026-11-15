extends SceneTree
## Misst Draw Calls, Objekte und FPS der Welt nach 5 s Laufzeit.
## Nutzer-Argumente: "raw" (ohne VSync messen), optional Pose name:yaw:pitch:dist:tx:ty:tz.

var _frames: int = 0
var _t0: int = 0
var _pose: PackedStringArray = []
var _raw: bool = false


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for arg: String in args:
		if arg == "raw":
			_raw = true
		elif arg.contains(":"):
			_pose = arg.split(":")
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1 and _raw:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _frames == 60 and _pose.size() == 7:
		var cam: Camera3D = current_scene.find_child("Camera3D", true, false) as Camera3D
		cam.set("yaw", float(_pose[1]))
		cam.set("pitch", float(_pose[2]))
		cam.set("distance", float(_pose[3]))
		cam.set("target", Vector3(float(_pose[4]), float(_pose[5]), float(_pose[6])))
		cam.set("_idle", -1000.0)
	if _frames == 120:
		_t0 = Time.get_ticks_msec()
	if _frames == 420:
		var ms: float = float(Time.get_ticks_msec() - _t0) / 300.0
		var sv: SubViewport = _sv(current_scene)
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
		print("SHADOW drawcalls=%d" % shadow)
		print("SV ", sv)
		print("PERF raw=%s ms/frame=%.2f fps=%.1f drawcalls=%d" % [str(_raw), ms, 1000.0 / ms, dc])
		return true
	return false


func _sv(n: Node) -> SubViewport:
	if n is SubViewport:
		return n as SubViewport
	for c: Node in n.get_children():
		var r: SubViewport = _sv(c)
		if r != null:
			return r
	return null
