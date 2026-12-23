extends RefCounted
## Times of a stretch of frames for `scene_cost.gd`: whole frame, scripts and physics (from the
## end of drawing to the start of drawing), drawing on the CPU, GPU, and the counters.

const KEYS: Array[String] = [
	"frame", "p95", "script", "draw", "render_cpu", "gpu", "calls", "tris", "vram", "people"
]

static var _frames := 0

var last_ms := 16.0

var _tree: SceneTree
var _view: RID
var _root: RID
var _people: Array[Node] = []
var _pre := 0
var _post := 0
var _last := 0
var _script := 0
var _draw := 0
var _cpu := 0.0
var _gpu := 0.0
var _calls := 0.0
var _tris := 0.0
var _times: PackedFloat64Array = []


func _init(tree: SceneTree, scene: Node) -> void:
	_tree = tree
	var sv := scene.get_node("PixelViewport/SubViewport") as SubViewport
	_view = sv.get_viewport_rid()
	_root = tree.root.get_viewport_rid()
	_people = scene.find_children("Citizens", "Node3D", true, false)
	for rid: RID in [_view, _root]:
		RenderingServer.viewport_set_measure_render_time(rid, true)
	RenderingServer.frame_pre_draw.connect(_on_pre)
	RenderingServer.frame_post_draw.connect(_on_post)


func _on_pre() -> void:
	_pre = Time.get_ticks_usec()
	if _post > 0:
		_script += _pre - _post


func _on_post() -> void:
	_post = Time.get_ticks_usec()
	_draw += _post - _pre


func begin() -> void:
	_times.clear()
	_script = 0
	_draw = 0
	_cpu = 0.0
	_gpu = 0.0
	_calls = 0.0
	_tris = 0.0
	_last = Time.get_ticks_usec()
	ServerProfil._sum.clear()
	_frames = 0


func frame() -> void:
	var now := Time.get_ticks_usec()
	last_ms = float(now - _last) / 1000.0
	_last = now
	_times.append(last_ms)
	_frames += 1
	_cpu += RenderingServer.get_frame_setup_time_cpu()
	for rid: RID in [_view, _root]:
		_cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	_calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_tris += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)


func result() -> Dictionary:
	var n := float(_times.size())
	var sum := 0.0
	for t: float in _times:
		sum += t
	var sorted := _times.duplicate()
	sorted.sort()
	return {
		"frame": sum / n,
		"p95": sorted[int(n * 0.95)],
		"script": _script / 1000.0 / n,
		"draw": _draw / 1000.0 / n,
		"render_cpu": _cpu / n,
		"gpu": _gpu / n,
		"calls": _calls / n,
		"tris": _tris / n / 1.0e6,
		"vram": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1.0e6,
		"people": _visible_people(),
	}


func _visible_people() -> float:
	var n := 0
	for holder: Node in _people:
		for c: Node in holder.get_children():
			n += int(c is Node3D and (c as Node3D).visible)
	return n


## Parts timed with [ServerProfil] since [method begin], in ms per frame.
static func profile_line() -> String:
	var out: PackedStringArray = []
	for part: String in ServerProfil._sum:
		out.append("%s=%.2f" % [part, ServerProfil._sum[part] / 1000.0 / maxi(_frames, 1)])
	return " ".join(out)


static func add(sum: Dictionary, one: Dictionary) -> void:
	for k: String in KEYS:
		sum[k] = float(sum.get(k, 0.0)) + float(one[k])
	sum["n"] = int(sum.get("n", 0)) + 1


static func line(r: Dictionary) -> String:
	var out: PackedStringArray = []
	for k: String in KEYS:
		out.append("%s=%.2f" % [k, r[k]])
	return " ".join(out)


## What is saved per frame when a part is off, next to the full picture measured in turns.
static func gain(on: Dictionary, off: Dictionary) -> String:
	var out: PackedStringArray = ["on=%.2f" % (float(on["frame"]) / float(on["n"]))]
	for k: String in KEYS:
		if k != "p95" and k != "vram":
			var d := float(on[k]) / float(on["n"]) - float(off[k]) / float(off["n"])
			out.append("%s-%.2f" % [k, d])
	return " ".join(out)
