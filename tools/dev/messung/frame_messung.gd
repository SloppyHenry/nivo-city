extends SceneTree
## Loading screen and frame times in the window: New game (Neontal) behind the
## loading screen, then 30 s standing from release, then an automatic drive.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/messung/frame_messung.gd [-- menu|build|vollbild|<switch>]
## For switches see `frame_schalter.gd`.
## "build": load build mode and switch to playing via the loading screen.
## "vollbild": exclusive fullscreen instead of a window. The window is always brought to the front;
## whether it stayed there is in the output per phase (otherwise macOS throttles drawing).
## Result: lines "FRAME ..." and `.tmp/frames_<phase>.csv`.

const STAND_MS := 30000
const DRIVE_MS := 25000
## Driving speed (m/s): over many building cells and tiles.
const SPEED := 18.0
const SHOT := ".tmp/shots/ui_ladebildschirm.png"
const Switches := preload("res://tools/dev/messung/frame_schalter.gd")

## Comparison: only the main menu (baseline noise of system and window).
var _idle := "menu" in OS.get_cmdline_user_args()
var _armed := false
var _build_path := "build" in OS.get_cmdline_user_args()
var _t0 := 0
var _last := 0
var _phase := "start"
var _phase_t := 0
var _frames: Array[Vector2] = []
var _shot_done := false
var _seen: PackedFloat64Array = []
## Times (µs) of the current frame: physics/scripts end, before and after drawing.
var _t_proc := 0
var _t_pre := 0
var _t_post := 0
var _script_ms := 0.0
var _draw_ms := 0.0
var _steps: PackedStringArray = []
var _step_ms: PackedInt64Array = []
var _route: PackedVector3Array = []
var _leg := 0
var _along := 0.0


func _initialize() -> void:
	LocalAccounts.current = {"konto": "konto_dev", "nick": "Dev"}  # without the login form
	RenderingServer.frame_pre_draw.connect(func() -> void: _t_pre = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _t_post = Time.get_ticks_usec())


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_usec()
	# Values of the previous frame: scripts from the frame start to drawing, then the drawing.
	_script_ms = float(_t_pre - _t_proc) / 1000.0
	_draw_ms = float(_t_post - _t_pre) / 1000.0
	_t_proc = now
	var ms := float(now - _last) / 1000.0
	_last = now
	match _phase:
		"start":
			if _idle:
				change_scene_to_file("res://src/ui/main_menu/main_menu.tscn")
				_phase = "leerlauf"
				_phase_t = Time.get_ticks_msec()
			else:
				_start()
		"leerlauf":
			if Time.get_ticks_msec() - _phase_t < 3000:
				if not _armed:
					_armed = true
					Switches.apply()
				return false
			_record(ms)
			if Time.get_ticks_msec() - _phase_t >= 3000 + STAND_MS:
				_report("leerlauf")
				return true
		"laden":
			_watch_loading()
		"wechsel":
			_watch_switch()
		"stehen":
			_record(ms)
			if Time.get_ticks_msec() - _phase_t >= STAND_MS:
				_report("stehen")
				_begin_drive()
		"fahrt":
			_drive(ms / 1000.0)
			_record(ms)
			if Time.get_ticks_msec() - _phase_t >= DRIVE_MS:
				_report("fahrt")
				return true
	return false


func _start() -> void:
	AudioServer.set_bus_mute(0, true)
	GameContext.reset()
	GameContext.play_only = not _build_path
	_t0 = Time.get_ticks_msec()
	root.get_node("SceneRouter").call("go_to", "res://src/build/build_world.tscn")
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	_phase = "laden"


func _watch_loading() -> void:
	var screen := WorldLoadScreen.current
	if screen == null:
		return
	_steps = screen.steps
	_step_ms = screen.step_ms
	if not _shot_done and screen.fraction >= 0.86:
		_shot_done = true
		root.get_texture().get_image().save_png(SHOT)
		_front()
	if screen.fraction < 1.0:
		return
	print("FRAME geladen nach %d ms" % (Time.get_ticks_msec() - _t0))
	for i: int in _steps.size():
		var end := _step_ms[i + 1] if i + 1 < _steps.size() else Time.get_ticks_msec()
		print("FRAME   %6d ms  %s" % [end - _step_ms[i], _steps[i]])
	if _build_path:
		_phase = "wechsel"
		_phase_t = Time.get_ticks_msec()
	else:
		_begin("stehen")


## Bring to the front, on request into exclusive fullscreen (still behind the loading screen).
func _front() -> void:
	if "vollbild" in OS.get_cmdline_user_args():
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, false)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	DisplayServer.window_move_to_foreground()


## First wait for the fade, then trigger B (play) and wait for the release.
func _watch_switch() -> void:
	var screen := WorldLoadScreen.current
	if _phase_t > 0:
		if screen == null and Time.get_ticks_msec() - _phase_t > 1000:
			WorldLoader.play(current_scene.get_node("BuildMode") as BuildMode)
			_t0 = Time.get_ticks_msec()
			_phase_t = 0
		return
	if screen == null or screen.fraction >= 1.0:
		print("FRAME Bauen->Spielen nach %d ms" % (Time.get_ticks_msec() - _t0))
		_begin("stehen")


func _begin(phase: String) -> void:
	_phase = phase
	_phase_t = Time.get_ticks_msec()
	_frames.clear()
	Switches.apply()
	var life := current_scene.find_child("CityLife", true, false)
	print(
		(
			"FRAME %s: offen=%d autos=%d leute=%d mode=%s"
			% [
				phase,
				life.call("pending_units"),
				(life.get("vehicles").get("vehicles") as Array).size(),
				(life.get("citizens").get("citizens") as Array).size(),
				current_scene.get_node("BuildMode").get("mode")
			]
		)
	)


func _record(ms: float) -> void:
	_frames.append(Vector2(Time.get_ticks_msec() - _phase_t, ms))
	var now := _monitors()
	if ms > 19.0:
		var at := Time.get_ticks_msec() - _phase_t
		var parts := "skript=%.1f zeichnen=%.1f" % [_script_ms, _draw_ms]
		print("FRAME   spitze %s %.1f ms bei %d | %s %s" % [_phase, ms, at, parts, _describe(now)])
	_seen = now


## Counters that explain a spike: scripts, physics, rendering, new pipelines, objects.
func _monitors() -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	for m: int in [
		Performance.TIME_PROCESS,
		Performance.TIME_PHYSICS_PROCESS,
		Performance.PIPELINE_COMPILATIONS_MESH,
		Performance.PIPELINE_COMPILATIONS_SURFACE,
		Performance.PIPELINE_COMPILATIONS_DRAW,
		Performance.PIPELINE_COMPILATIONS_SPECIALIZATION,
		Performance.OBJECT_COUNT,
		Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME,
		Performance.RENDER_VIDEO_MEM_USED,
	]:
		out.append(Performance.get_monitor(m))
	var view := root.find_child("SubViewport", true, false) as SubViewport
	var cpu := 0.0
	var gpu := 0.0
	if view != null:
		var rid := view.get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		cpu = RenderingServer.viewport_get_measured_render_time_cpu(rid)
		gpu = RenderingServer.viewport_get_measured_render_time_gpu(rid)
	out.append(cpu + RenderingServer.get_frame_setup_time_cpu())
	out.append(gpu)
	return out


func _describe(now: PackedFloat64Array) -> String:
	if _seen.size() != now.size():
		return ""
	return (
		"proc=%.1f phys=%.1f cpu=%.1f gpu=%.1f pipe=%d/%d/%d/%d obj=%+d dc=%d vram=%+d"
		% [
			now[0] * 1000.0,
			now[1] * 1000.0,
			now[9],
			now[10],
			int(now[2] - _seen[2]),
			int(now[3] - _seen[3]),
			int(now[4] - _seen[4]),
			int(now[5] - _seen[5]),
			int(now[6] - _seen[6]),
			int(now[7]),
			int(now[8] - _seen[8])
		]
	)


## Route: the longest street of the plan.
func _begin_drive() -> void:
	var streets := current_scene.find_child("Streets", true, false) as StreetBuilder
	var best := 0.0
	for r: StreetPlanData.Poly in streets.plan.roads:
		var length := StreetMesher.path_length(r.points)
		if length > best:
			best = length
			_route = PackedVector3Array(r.points)
	print("FRAME Route %.0f m" % best)
	_leg = 0
	_along = 0.0
	_begin("fahrt")


func _drive(delta: float) -> void:
	var car: Node3D = current_scene.get_node("DriveController").get("car")
	if car == null or _route.size() < 2:
		return
	_along += SPEED * delta
	while _along > _route[_leg].distance_to(_route[_leg + 1]):
		_along -= _route[_leg].distance_to(_route[_leg + 1])
		_leg += 1
		if _leg >= _route.size() - 1:
			_route.reverse()
			_leg = 0
	var a := _route[_leg]
	var b := _route[_leg + 1]
	var at := a.move_toward(b, _along)
	var dir := b - a
	car.call("place", Vector2(at.x, at.z), atan2(dir.x, dir.z))


func _report(phase: String) -> void:
	var times: Array[float] = []
	var csv := "ms_seit_start,frame_ms\n"
	var sum := 0.0
	var over := 0
	for f: Vector2 in _frames:
		times.append(f.y)
		sum += f.y
		over += int(f.y > 20.0)
		csv += "%d,%.2f\n" % [int(f.x), f.y]
	times.sort()
	var tail := maxi(1, times.size() / 100)
	var worst := 0.0
	for i: int in tail:
		worst += times[times.size() - 1 - i]
	print(
		(
			"FRAME %s n=%d mittel=%.2f p99=%.2f max=%.2f ueber20=%d low1=%.1f fps"
			% [
				phase,
				times.size(),
				sum / times.size(),
				times[times.size() - 1 - tail],
				times[times.size() - 1],
				over,
				1000.0 / (worst / tail)
			]
		)
	)
	var focus := DisplayServer.window_is_focused()
	print("FRAME %s Fenster im Vordergrund: %s" % [phase, focus])
	var file := FileAccess.open(".tmp/frames_%s.csv" % phase, FileAccess.WRITE)
	file.store_string(csv)
