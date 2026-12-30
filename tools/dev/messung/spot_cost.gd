@warning_ignore_start(
	"untyped_declaration", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument"
)
extends SceneTree
## What one spot of a map costs per frame: four views at eye height, then the same with parts
## of the scene switched off one after another. Window, own HOME, nothing else running:
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/messung/spot_cost.gd \
##     <map folder or "nivo"> <x> <z> [picture prefix [pictures: nothing else]]

const MapPick := preload("res://tools/dev/messung/map_pick.gd")
const FRAMES := 40
const SETTLE := 25
const PARTS: Array[String] = [
	"Streets", "CityLife", "CityNeon", "ParkedCars", "RoadStore", "TerrainView", "Innenraeume"
]

var _view: SubViewport
var _cam := Camera3D.new()
var _at := Vector3.ZERO
var _shots := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if not MapPick.begin(args[1]):
		quit(1)
		return
	while not WorldLoadScreen.is_active():
		await process_frame
	while WorldLoadScreen.is_active():
		await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_view = current_scene.get_node("PixelViewport/SubViewport")
	RenderingServer.viewport_set_measure_render_time(_view.get_viewport_rid(), true)
	var scene: Node3D = _view.get_node("Scene3D")
	var x := float(args[2])
	var z := float(args[3])
	var map := MapSource.map_for(CityBuildings.PLAN)
	var field := TerrainCodec.decode(map.terrain) if not map.terrain.is_empty() else null
	_at = Vector3(x, (field.height_at(x, z) if field != null else 0.0) + 2.0, z)
	_shots = args[4] if args.size() > 4 else ""
	scene.add_child(_cam)
	_cam.far = (_view.get_camera_3d() as Camera3D).far
	_cam.global_position = _at
	await _wait(900)
	await _measure("all")
	_shots = ""
	if "pictures" in args:
		root.get_node(^"SceneRouter").call(&"quit_clean")
		return
	for part: Array in _parts(scene):
		part[1].call(false)
		await _measure("- " + str(part[0]))
		part[1].call(true)
	await _measure("all again")
	root.get_node(^"SceneRouter").call(&"quit_clean")


## [name, Callable(on)] of everything that can be switched off.
func _parts(scene: Node3D) -> Array:
	var city: Node = scene.get_node("Buildings")
	var groups := {"near": [], "far": [], "shade": [], "plants": [], "rest": []}
	for n: Node in city.get_children():
		if not n is Node3D:
			continue
		var s := String(n.name)
		var kind := "near" if n is MultiMeshInstance3D else "rest"
		if BuildingBatch.PLANT_END.has(s.get_slice("_", 0)):
			kind = "plants"
		elif s.ends_with("_schatten"):
			kind = "shade"
		elif s.ends_with("_fern"):
			kind = "far"
		groups[kind].append(n)
	var out := []
	for g: String in groups:
		print("SPOT nodes %-7s %d" % [g, groups[g].size()])
		out.append(["buildings " + g, _shown.bind(groups[g])])
	for c: Node in scene.get_children():
		if PARTS.has(String(c.name)):
			out.append([String(c.name), _shown.bind([c])])
	var lights := scene.find_children("*", "Light3D", true, false)
	out.append(["all shadows", func(on: bool): _shadows(lights, on)])
	out.append(["scripts", _scripts.bind(scene)])
	out.append(["3D pixels /4", func(on: bool): _view.scaling_3d_scale *= 2.0 if on else 0.5])
	return out


func _shown(on: bool, nodes: Array) -> void:
	for n in nodes:
		if is_instance_valid(n) and n.is_inside_tree():
			n.set_process(on)
			if n is VisualInstance3D:
				RenderingServer.instance_set_layer_mask(n.get_instance(), 1 if on else 0)
			else:
				n.visible = on


func _shadows(lights: Array, on: bool) -> void:
	for l: Light3D in lights:
		if not on:
			l.set_meta(&"had", l.shadow_enabled)
		l.shadow_enabled = on and bool(l.get_meta(&"had", false))


func _scripts(on: bool, scene: Node) -> void:
	scene.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _wait(n: int) -> void:
	for i: int in n:
		_cam.make_current()
		await process_frame


func _measure(label: String) -> void:
	var sum := PackedFloat64Array([0, 0, 0, 0, 0, 0])
	for dir: int in 4:
		_cam.rotation = Vector3(0.0, dir * PI / 2.0, 0.0)
		await _wait(SETTLE)
		if not _shots.is_empty():
			_view.get_texture().get_image().save_png("%s_%d.png" % [_shots, dir])
			await _wait(10)
		var t0 := Time.get_ticks_usec()
		for i: int in FRAMES:
			await process_frame
			var rid := _view.get_viewport_rid()
			sum[1] += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			sum[2] += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			sum[3] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sum[0] += (Time.get_ticks_usec() - t0) / 1000.0
		sum[4] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sum[5] += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var n := 4.0 * FRAMES
	print(
		(
			"SPOT %-24s frame %6.1f  draw-cpu %6.1f  gpu %6.1f  process %6.1f ms  calls %6d  tris %5.1f M"
			% [label, sum[0] / n, sum[1] / n, sum[2] / n, sum[3] / n, sum[4] / 4, sum[5] / 4e6]
		)
	)
