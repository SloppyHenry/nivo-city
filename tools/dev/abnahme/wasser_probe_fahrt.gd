extends RefCounted
## Ride along the Neontal river for the water probe: longest and usual frame with and without
## renewing the pictures of the surroundings ([CityMirror]), and the pictures themselves.

const FROM := Vector3(-300, 3.0, -545)
const TO := Vector3(300, 3.0, -545)
const SECONDS := 12.0
const ROUNDS := 5
const SHOT := "res://.tmp/shots/wasser_probe/%s_%d.png"

var _tree: SceneTree
var _cam: Camera3D
var _mirror: CityMirror


## [param plain_first]: the first two rides are without pictures, else with them.
func run(tree: SceneTree, bm: Node, cam: Camera3D, plain_first: bool) -> void:
	_tree = tree
	_cam = cam
	var sv: SubViewport = bm.get("_sv")
	WaterMaterial.fresh = true
	var settings: Node = tree.root.get_node("Settings")
	settings.get("data").graphics.ssr = false
	settings.emit_signal(&"changed", &"graphics")
	_mirror = sv.find_child("Stadtspiegel", true, false)
	print("WASSERPROBE START aufnahmen=%d" % _mirror.taken)
	for r: int in ROUNDS + 1:
		for on: bool in [not plain_first, plain_first]:
			_mirror.set_process(on)
			_report("%d %s" % [r, "mit" if on else "ohne"], await _ride())
	await _cost(_mirror)
	save(_mirror, "rundum")


## Frames of one ride, looking at the city: [ms, pictures taken, pipelines built, nodes added,
## seconds since the start].
func _ride() -> Array:
	var out := []
	var t0 := Time.get_ticks_usec()
	var last := t0
	var was := [_mirror.taken, _pipelines(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)]
	while true:
		var way := (Time.get_ticks_usec() - t0) / 1e6 / SECONDS
		if way >= 1.0:
			break
		var eye := FROM.lerp(TO, way)
		_cam.look_at_from_position(eye, eye + Vector3(20, 3, 100), Vector3.UP)
		_cam.make_current()
		await _tree.process_frame
		var now := Time.get_ticks_usec()
		var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
		var on := [_mirror.taken, _pipelines(), nodes]
		out.append(
			[(now - last) / 1e3, on[0] - was[0], on[1] - was[1], on[2] - was[2], way * SECONDS]
		)
		was = on
		last = now
	return out


func _pipelines() -> int:
	var n := 0
	for i: RenderingServer.RenderingInfo in [
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
		RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION,
	]:
		n += RenderingServer.get_rendering_info(i)
	return n


## Frames with a picture (and the one after it) beside all others, then the longest ones.
func _report(label: String, frames: Array) -> void:
	var near := []
	var other := []
	var sums := [0, 0, 0]
	for i: int in frames.size():
		var f: Array = frames[i]
		for k: int in 3:
			sums[k] += maxi(0, f[k + 1])
		var with_picture: bool = f[1] > 0 or (i > 0 and frames[i - 1][1] > 0)
		(near if with_picture else other).append(f[0])
	print("WASSERPROBE FAHRT %-6s aufnahmen=%d pipelines=%d knoten=%d" % ([label] + sums))
	print("  bei aufnahme: %s" % _spread(near))
	print("  sonst:        %s" % _spread(other))
	var order := range(frames.size())
	order.sort_custom(func(a: int, b: int) -> bool: return frames[a][0] > frames[b][0])
	for i: int in order.slice(0, 5):
		var f: Array = frames[i]
		var ago := 0
		while ago <= i and frames[i - ago][1] == 0:
			ago += 1
		print(
			(
				"  lang %.1f ms bei %.2f s aufnahme_vor=%s pipelines=%d knoten=%d"
				% [f[0], f[4], str(ago) if ago <= i else "-", f[2], f[3]]
			)
		)


func _spread(ms: Array) -> String:
	if ms.is_empty():
		return "-"
	ms.sort()
	var n := ms.size()
	return "n=%d median=%.1f p95=%.1f max=%.1f ms" % [n, ms[n / 2], ms[int(n * 0.95)], ms[n - 1]]


## Render time of a single picture: each drawn in every frame for a while (a picture drawn
## only once is not timed by the engine).
func _cost(mirror: CityMirror) -> void:
	mirror.set_process(false)
	var gpu := []
	var cpu := []
	for v: SubViewport in mirror.get("_views"):
		var rid := v.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var g := []
		var c := []
		for k: int in 90:
			await _tree.process_frame
			if k >= 30:
				g.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
				c.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		g.sort()
		c.sort()
		gpu.append(snappedf(g[30], 0.01))
		cpu.append(snappedf(c[30], 0.01))
	print("WASSERPROBE AUFNAHME je Bild gpu_ms=%s cpu_ms=%s" % [gpu, cpu])


## The four pictures as files <name>_0 … 3 (north, east, south, west).
static func save(mirror: CityMirror, name: String) -> void:
	print("WASSERPROBE RUNDUM %s bei %s" % [name, mirror.get("_at")])
	var i := 0
	for v: SubViewport in mirror.get("_views"):
		var img := v.get_texture().get_image()
		img.convert(Image.FORMAT_RGBAF)
		img.linear_to_srgb()
		img.convert(Image.FORMAT_RGB8)
		img.save_png(SHOT % [name, i])
		i += 1
