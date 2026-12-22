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


func run(tree: SceneTree, bm: Node, cam: Camera3D) -> void:
	_tree = tree
	_cam = cam
	var sv: SubViewport = bm.get("_sv")
	WaterMaterial.fresh = true
	var settings: Node = tree.root.get_node("Settings")
	settings.get("data").graphics.ssr = false
	settings.emit_signal(&"changed", &"graphics")
	var mirror: CityMirror = sv.find_child("Stadtspiegel", true, false)
	await _ride()
	for r: int in ROUNDS:
		for on: bool in [false, true]:
			mirror.set_process(on)
			var before := mirror.taken
			var ms: Array = await _ride()
			_report("mit" if on else "ohne", ms, mirror.taken - before)
	await _cost(mirror)
	save(mirror, "rundum")


## Frame times in ms of one ride, looking at the city.
func _ride() -> Array:
	var out := []
	var t0 := Time.get_ticks_usec()
	var last := t0
	while true:
		var way := (Time.get_ticks_usec() - t0) / 1e6 / SECONDS
		if way >= 1.0:
			break
		var eye := FROM.lerp(TO, way)
		_cam.look_at_from_position(eye, eye + Vector3(20, 3, 100), Vector3.UP)
		_cam.make_current()
		await _tree.process_frame
		var now := Time.get_ticks_usec()
		out.append((now - last) / 1000.0)
		last = now
	return out


func _report(label: String, ms: Array, taken: int) -> void:
	ms.sort()
	var n := ms.size()
	print(
		(
			"WASSERPROBE FAHRT %-4s aufnahmen=%d bilder=%d median=%.2f p99=%.2f laengstes=%.2f ms"
			% [label, taken, n, ms[n / 2], ms[int(n * 0.99)], ms[n - 1]]
		)
	)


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
