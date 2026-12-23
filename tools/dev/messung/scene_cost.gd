extends SceneTree
## Frame cost per situation, split into scripts, drawing on the CPU and GPU, and the gain when
## single parts are switched off. Starts a real new game behind the loading screen; needs a window.
##   godot --path . --audio-driver Dummy --resolution 1280x720 --script tools/dev/start.gd \
##     -- res://tools/dev/messung/scene_cost.gd [view:<name>]... [part:<name>|parts|scripts]... \
##        [preset:<0-3>] [weather:<name>] [shot:<prefix>] [sec:<s>] [tree] [profil] [tris]
## Without preset: the settings of the user folder. Parts are measured in turns with the full
## picture (off, on, off, on), so slow drift does not count as gain. Result: lines "COST ...".
## profil: also ms per frame of the parts timed with [ServerProfil].

const Views := preload("res://tools/dev/messung/scene_cost_views.gd")
const Parts := preload("res://tools/dev/messung/scene_cost_parts.gd")
const Tris := preload("res://tools/dev/messung/scene_cost_tris.gd")
const Meter := preload("res://tools/dev/messung/scene_cost_meter.gd")
## Times each part is switched off and on again.
const ROUNDS := 2
## Frames without measuring after every change.
const REST := 25

var _views: PackedStringArray = []
var _wanted: PackedStringArray = []
var _all_parts := false
var _scripts := false
var _tree := false
var _tris := false
var _shot := ""
var _seconds := 6.0
var _preset := -1
var _weather := "klar"


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var value := arg.get_slice(":", 1)
		match arg.get_slice(":", 0):
			"view":
				_views.append(value)
			"part":
				_wanted.append(value)
			"parts":
				_all_parts = true
			"preset":
				_preset = int(value)
			"weather":
				_weather = value
			"shot":
				_shot = value
			"sec":
				_seconds = float(value)
			"scripts":
				_scripts = true
			"tree":
				_tree = true
			"tris":
				_tris = true
			"profil":
				ServerProfil.on = true
	if _views.is_empty():
		_views = PackedStringArray(Views.NAMES)
	_run()


func _run() -> void:
	seed(1)
	LocalAccounts.current = {"konto": "konto_dev", "nick": "Dev"}  # without the login form
	Engine.set_meta(&"weather_forced", _weather)
	AudioServer.set_bus_mute(0, true)
	if _preset >= 0:
		GraphicsPresets.apply(_preset as SettingsOptions.Preset, Settings.data.graphics)
	GameContext.reset()
	GameContext.play_only = true
	SceneRouter.go_to("res://src/build/build_world.tscn")
	while WorldLoadScreen.current == null:
		await process_frame
	while WorldLoadScreen.current != null:
		await process_frame
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_move_to_foreground()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_print_setup()
	var views := Views.new(current_scene)
	var parts := Parts.new(current_scene)
	if _tree:
		parts.dump()
	for v: String in _views:
		await _measure_view(views, parts, v)
	quit()


func _print_setup() -> void:
	var g := Settings.data.graphics
	var sv := current_scene.get_node("PixelViewport/SubViewport") as SubViewport
	print(
		(
			"COST setup preset=%d size=%s window=%s light=%d shadows=%d ssao=%s ssr=%s vfog=%s"
			% [
				g.preset,
				sv.size,
				DisplayServer.window_get_size(),
				g.light_quality,
				g.shadows,
				g.ssao,
				g.ssr,
				g.volumetric_fog
			]
		)
	)


func _measure_view(views: Views, parts: Parts, view: String) -> void:
	await views.enter(view)
	var meter := Meter.new(self, current_scene)
	var base := await _sample(meter, views, _seconds)
	print("COST view=%s %s" % [view, Meter.line(base)])
	if _tris:
		var world := current_scene.get_node("PixelViewport/SubViewport/Scene3D") as Node3D
		Tris.dump(world)
		Tris.dump_lamps(world)
	if ServerProfil.on:
		print("COST profil=%s %s" % [view, Meter.profile_line()])
	if not _shot.is_empty():
		_save(view)
	var names := PackedStringArray(parts.names()) if _all_parts else _wanted
	if _scripts:
		names.append_array(PackedStringArray(parts.scripts()))
	elif Array(names).any(func(n: String) -> bool: return n.begins_with("script=")):
		parts.scripts()
	for part: String in names:
		var off := {}
		var on := {}
		for i: int in ROUNDS:
			parts.set_off(part, true)
			Meter.add(off, await _sample(meter, views, _seconds * 0.4))
			if not _shot.is_empty() and i == 0:
				_save(view + "_ohne_" + part)
			parts.set_off(part, false)
			Meter.add(on, await _sample(meter, views, _seconds * 0.4))
		print("COST part=%s view=%s %s" % [part, view, Meter.gain(on, off)])
	views.leave()


func _sample(meter: Meter, views: Views, seconds: float) -> Dictionary:
	for i: int in REST:
		views.tick(1.0 / 60.0)
		await process_frame
	meter.begin()
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		views.tick(meter.last_ms / 1000.0)
		await process_frame
		meter.frame()
	return meter.result()


func _save(label: String) -> void:
	root.get_texture().get_image().save_png(".tmp/m1/%s_%s.png" % [_shot, label])
