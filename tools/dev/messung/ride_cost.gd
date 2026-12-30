@warning_ignore_start("untyped_declaration", "unsafe_method_access")
@warning_ignore_start("unsafe_property_access", "unsafe_call_argument")
extends SceneTree
## Hitches while moving: the figure stands, walks (4 m/s) and rides a car (18 m/s) along the
## streets of a map from one spot, always the same way. Prints per part the mean, the slowest
## frames and what happened in them, and the memory of the process.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/messung/ride_cost.gd \
##     <map folder or "nivo"> <x> <z> [stand,walk,ride,fast]

const MapPick := preload("res://tools/dev/messung/map_pick.gd")
const PARTS := {
	"stand": [0.0, 15.0], "walk": [4.0, 60.0], "ride": [18.0, 75.0], "fast": [50.0, 40.0]
}
const SLOW_MS := 40.0
const SlowNodes := preload("res://tools/dev/messung/slow_nodes.gd")
const Tour := preload("res://tools/dev/messung/memory_tour.gd")

var _way := PackedVector3Array()
var _leg := 0
var _along := 0.0
var _walker: Node = null
var _stages: NearStages = null
## Nodes added in the current frame: path above and class or script -> count.
var _added := {}


func _initialize() -> void:
	_run.call_deferred()


var _was := 0
var _tm := PackedInt64Array([0, 0, 0, 0])


func _tick(i: int) -> void:
	_tm[i] = Time.get_ticks_usec()


func _run() -> void:
	physics_frame.connect(_tick.bind(0))
	process_frame.connect(_tick.bind(1))
	RenderingServer.frame_pre_draw.connect(_tick.bind(2))
	RenderingServer.frame_post_draw.connect(_tick.bind(3))
	var args := OS.get_cmdline_user_args()
	var t0 := Time.get_ticks_msec()
	if not MapPick.begin(args[1]):
		quit(1)
		return
	while not WorldLoadScreen.is_active():
		await process_frame
	while WorldLoadScreen.is_active():
		await process_frame
	node_added.connect(_note)
	_stages = (current_scene.find_child("Buildings", true, false) as CityBuildings).stages
	print("RIDE playable after %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await create_timer(8.0).timeout
	await MapPick.go_out(self)
	await create_timer(5.0).timeout
	print("RIDE still at home: ", MapPick.indoors(self).home.is_inside())
	var streets := current_scene.find_child("Streets", true, false) as StreetBuilder
	_plan_way(streets.graph, Vector3(float(args[2]), 0.0, float(args[3])))
	SlowNodes.watch(self)
	_move(0.0)  # the jump to the way loads its houses, that is no hitch of the walk
	await create_timer(12.0).timeout
	var only := args[4].split(",") if args.size() > 4 else PackedStringArray(PARTS.keys())
	for part: String in only:
		if part == "ride":
			_get_a_car()
		await _part(part, PARTS[part][0], PARTS[part][1])
	root.get_node(^"SceneRouter").call(&"quit_clean")


## From the node next to [param from] along the edges, fixed choice at every junction.
func _plan_way(graph: StreetGraph, from: Vector3) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var at := from
	var used := {}
	while _way.size() < 4000:
		var best: StreetGraph.Edge = null
		var turned := false
		var score := INF
		for e: StreetGraph.Edge in graph.edges:
			for back: bool in [false, true]:
				var start := e.points[-1] if back else e.points[0]
				var d := Vector2(start.x - at.x, start.z - at.z).length()
				var s := d + int(used.get(e, 0)) * 60.0 + dice.randf() * 4.0
				if s < score:
					score = s
					best = e
					turned = back
		used[best] = int(used.get(best, 0)) + 1
		var points := PackedVector3Array(best.points)
		if turned:
			points.reverse()
		_way.append_array(points)
		at = points[-1]
		if used.size() > 60:
			break


func _note(n: Node) -> void:
	var script := n.get_script() as Script
	var kind := n.get_class() if script == null else script.resource_path.get_file()
	var up := n.get_parent()
	var above := up.get_script() as Script if up != null else null
	var key := "%s<%s" % [kind, up.name if above == null else above.resource_path.get_file()]
	_added[key] = int(_added.get(key, 0)) + 1


## The three kinds of nodes most often added in this frame.
func _top() -> String:
	var keys := _added.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _added[a] > _added[b])
	var out := ""
	for k: String in keys.slice(0, 3):
		out += "; %d %s" % [_added[k], k]
	return out


## Where the time of the last frame went: scripts, physics, and drawing on processor and card.
func _shares() -> String:
	var view := current_scene.get_node("PixelViewport/SubViewport") as SubViewport
	var id := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(id, true)
	var out := "; process %.0f, setup %.0f, draw cpu %.0f gpu %.0f, video %.0f MB"
	return (
		out
		% [
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			RenderingServer.get_frame_setup_time_cpu(),
			RenderingServer.viewport_get_measured_render_time_cpu(id),
			RenderingServer.viewport_get_measured_render_time_gpu(id),
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
		]
	)


func _get_a_car() -> void:
	var drive: DriveController = current_scene.get_node("DriveController")
	var life := current_scene.find_child("CityLife", true, false) as CityLife
	current_scene.get_node("PlayerModeSwitch").call(&"_remove_avatar")
	drive.start(life.vehicles.vehicles[0])
	current_scene.get_node("PlayerModeSwitch").emit_signal(&"jumped")  # the server lets it jump


func _move(meters: float) -> void:
	_along += meters
	while _leg < _way.size() - 2 and _along > _way[_leg].distance_to(_way[_leg + 1]):
		_along -= _way[_leg].distance_to(_way[_leg + 1])
		_leg += 1
	var a := _way[_leg]
	var b := _way[_leg + 1]
	var at := a.move_toward(b, _along)
	var yaw := atan2(b.x - a.x, b.z - a.z)
	var drive: DriveController = current_scene.get_node("DriveController")
	var who: Node = drive.car
	if who == null:
		if _walker == null:
			_walker = _figure()
		who = _walker
	who.call("place", Vector2(at.x, at.z), yaw)


func _figure() -> Node:
	for n: Node in root.find_children("*", "Node3D", true, false):
		if n is AvatarController:
			return n
	return null


func _part(label: String, speed: float, seconds: float) -> void:
	var times := PackedFloat64Array()
	var slow: PackedStringArray = []
	var before := _seen()
	var began := Time.get_ticks_usec()
	var last := began
	var coarse := [0, 0]
	while last - began < seconds * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		times.append(ms)
		if ms > 40.0:
			print(
				(
					"FRAME %.0f ms ends %d: nodes %.0f, draw %.0f, after %.0f, physics %.0f"
					% [
						ms,
						Time.get_ticks_msec(),
						(_tm[2] - _was) / 1000.0,
						(_tm[3] - _tm[2]) / 1000.0,
						(now - _tm[3]) / 1000.0,
						(now - _tm[0]) / 1000.0
					]
				)
			)
		_was = now
		var seen := _seen()
		if ms > SLOW_MS:
			var where := _way[_leg]
			slow.append(
				(
					"%.0f ms at %.1f s (%d/%d): %d pipelines, %+d objects, %+d nodes, physics %.0f"
					% [
						ms,
						(now - began) / 1e6,
						where.x,
						where.z,
						seen[0] - before[0],
						seen[1] - before[1],
						seen[2] - before[2],
						Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
					]
				)
			)
			slow[-1] += "; slow: %s" % SlowNodes.before + _shares() + _top()
		_added.clear()
		before = seen
		var missing := _coarse()
		coarse = [coarse[0] + int(missing > 0), maxi(coarse[1], missing)]
		if speed > 0.0:
			_move(speed * minf(ms, 100.0) / 1000.0)
	times.sort()
	var sum := 0.0
	var over := [0, 0, 0]
	for t: float in times:
		sum += t
		for i: int in 3:
			over[i] += int(t > [50.0, 100.0, 200.0][i])
	_print(label, times, sum, over)
	SlowNodes.report()
	print("RIDE    frames with a close house still coarse: %d, at most %d stacks" % coarse)
	var worst := Array(slow)
	worst.sort_custom(func(a: String, b: String) -> bool: return int(a) > int(b))
	for s: String in worst.slice(0, 20):
		print("RIDE    ", s)


## Stacks of houses that should show their near stage but do not have it yet.
func _coarse() -> int:
	return 0 if _stages == null else _stages.coarse()


func _print(label: String, times: PackedFloat64Array, sum: float, over: Array) -> void:
	var n := times.size()
	var line := "RIDE %-6s mean %5.1f  p95 %5.1f  p99 %5.1f  longest %6.1f ms"
	print(line % [label, sum / n, times[int(n * 0.95)], times[int(n * 0.99)], times[n - 1]])
	print("RIDE    over 50/100/200 ms: %s of %d, footprint %d MB" % [over, n, Tour._footprint()])
	var used := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var video := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	if _stages != null:
		var stands := 0
		for stack: Array in _stages._stacks.values():
			stands += int(_stages._city.has_node(BuildingBatch.label_of(stack[0])))
		var held := BuildingNear._held.size()
		var left := BuildingNear._loading.size()
		print(
			(
				"RIDE    near stages: %d stand, %d wait, %d models held, %d loaded and left"
				% [stands, _stages.pending(), held, left]
			)
		)
	var pictures := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	var meshes := Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0
	print(
		(
			"RIDE    static %.0f MB, video %.0f MB, textures %.0f, buffers %.0f"
			% [used, video, pictures, meshes]
		)
	)


static func _seen() -> PackedInt64Array:
	var pipes := 0
	for m: int in [
		Performance.PIPELINE_COMPILATIONS_MESH,
		Performance.PIPELINE_COMPILATIONS_SURFACE,
		Performance.PIPELINE_COMPILATIONS_DRAW,
		Performance.PIPELINE_COMPILATIONS_SPECIALIZATION
	]:
		pipes += int(Performance.get_monitor(m))
	return [
		pipes,
		int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	]
