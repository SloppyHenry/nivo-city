extends SceneTree
## Load time and memory along a play session: main menu, first map, second map, main menu.
## Call (window, own HOME so that saves and caches stay untouched):
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/messung/memory_tour.gd \
##     [census] [map folder or "nivo"] ...
## Prints one row per step; `footprint` (macOS) counts the memory of the whole process.

const CALM_MS := 4000
const LIMIT_MS := 900000

var _last := 0
var _seen := ""


func _initialize() -> void:
	_run()


func _run() -> void:
	_last = Time.get_ticks_msec()
	_row("engine")
	var router := root.get_node(^"SceneRouter")
	change_scene_to_file(router.get("MAIN_MENU"))
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	_row("menu, first picture")
	await _calm()
	_row("menu, calm")
	var args := OS.get_cmdline_user_args()
	args.remove_at(0)
	var census := args.has("census")
	if census:
		args.remove_at(args.find("census"))
	for map: String in args:
		_last = Time.get_ticks_msec()
		_seen = ""
		SaveLauncher.begin("" if map == "nivo" else map)
		await _loaded()
		_row("%s, playable" % map.get_file())
		await _calm()
		_row("%s, calm" % map.get_file())
		if census:
			load("res://tools/dev/messung/memory_census.gd").call(&"print_all", root)
		_last = Time.get_ticks_msec()
		router.call(&"go_to", router.get("MAIN_MENU"))
		while current_scene == null or current_scene.name != &"MainMenu" or router.call(&"is_busy"):
			await process_frame
		_row("back in the menu")
		await _calm()
		_row("back in the menu, calm")
	router.call(&"quit_clean")


## Until the loading screen is gone; one row per step of the loaders.
func _loaded() -> void:
	var t0 := Time.get_ticks_msec()
	while not WorldLoadScreen.is_active():
		await process_frame
	var to_screen := LoadReport.sink
	LoadReport.sink = func(text: String, value: float) -> void:
		_step(text)
		to_screen.call(text, value)
	while WorldLoadScreen.is_active() and Time.get_ticks_msec() - t0 < LIMIT_MS:
		var steps := WorldLoadScreen.current.steps
		if not steps.is_empty():
			_step(steps[steps.size() - 1])
		await process_frame


func _step(text: String) -> void:
	if text != _seen:
		_seen = text
		_row("  > " + text)


func _calm() -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < CALM_MS:
		await process_frame


## Time since the start of the step, memory of the process and the engine's own counters.
func _row(label: String) -> void:
	var now := Time.get_ticks_msec()
	print(
		(
			"TOUR %-44s %7.1f s  foot %6d  static %5d  tex %5d  buf %5d  obj %7d  res %6d  nodes %6d"
			% [
				label,
				(now - _last) / 1000.0,
				_footprint(),
				_mb(Performance.MEMORY_STATIC),
				_mb(Performance.RENDER_TEXTURE_MEM_USED),
				_mb(Performance.RENDER_BUFFER_MEM_USED),
				Performance.get_monitor(Performance.OBJECT_COUNT),
				Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			]
		)
	)


static func _mb(what: Performance.Monitor) -> int:
	return int(Performance.get_monitor(what) / 1048576.0)


## MB; Linux: resident memory; -1 elsewhere.
static func _footprint() -> int:
	if OS.get_name() == "Linux":
		for line: String in FileAccess.get_file_as_string("/proc/self/status").split("\n"):
			if line.begins_with("VmRSS:"):
				return int(line.trim_prefix("VmRSS:").strip_edges().to_int() / 1024.0)
	if OS.get_name() != "macOS":
		return -1
	var out: Array = []
	OS.execute("footprint", ["-f", "bytes", "-p", str(OS.get_process_id())], out)
	for line: String in str(out[0]).split("\n"):
		if line.contains("Footprint:"):
			return int(
				line.get_slice("Footprint:", 1).strip_edges().get_slice(" ", 0).to_int() / 1048576
			)
	return -1
