extends SceneTree
## Misst Draw Calls, Objekte und FPS der Welt nach 5 s Laufzeit.

var _frames: int = 0
var _t0: int = 0


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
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
		print("SV ", sv)
		print("PERF ms/frame=%.2f fps=%.1f drawcalls=%d" % [ms, 1000.0 / ms, dc])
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
