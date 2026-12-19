extends SceneTree
## Look comparison against `tools/dev/referenz/3_ingame_look.webp`: street level
## images from fixed cameras next to street lamps (wet asphalt, sidewalk, sky,
## glow). Writes .tmp/shots/look_<tag>_<view>.png. Tag via `-- tag=<name>`,
## `-- wetter=<lage>` forces a weather situation (e.g. gewitter, schnee),
## `-- ssr=1` forces the reflections on regardless of the saved option,
## `-- env.<property>=<number>` overrides an Environment property (e.g.
## `env.glow_bloom=0.1`), `hud=0` hides the HUD, `lampen=1,3,4` picks the
## street views (sevenths along the lamp list, default 1,2,5). Prints per image the share of blown-out pixels
## (all channels >= 0.94) and the mean brightness. `-- warte=<frames>` waits longer
## before the first image (default 400), e.g. so traffic can leave tracks in snow.
##   godot --path . --resolution 1672x941 -s res://tools/dev/bilder/look_shot.gd -- tag=nachher
## Dynamically typed (autoloads).

var _f: int = 0
var _tag: String = "jetzt"
var _ssr: bool = false
var _cam: Camera3D = null
var _jobs: Array = []
var _env_overrides: Dictionary = {}
var _hide_hud: bool = false
var _lamp_steps: Array = [1, 2, 5]
var _wait_frames: int = 400


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("tag="):
			_tag = arg.trim_prefix("tag=")
		elif arg.begins_with("wetter="):
			Engine.set_meta(&"weather_forced", arg.trim_prefix("wetter="))
		elif arg == "hud=0":
			_hide_hud = true
		elif arg.begins_with("lampen="):
			_lamp_steps = Array(arg.trim_prefix("lampen=").split(",")).map(
				func(t: String) -> int: return int(t)
			)
		elif arg.begins_with("warte="):
			_wait_frames = int(arg.trim_prefix("warte="))
		elif arg == "ssr=1":
			_ssr = true
		elif arg.begins_with("env.") and arg.contains("="):
			var kv := arg.trim_prefix("env.").split("=")
			_env_overrides[kv[0]] = float(kv[1])
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_f += 1
	if _f < _wait_frames:
		return false
	if _cam == null:
		print("SNOWCAPS ms ", SnowCaps.build_usec / 1000)  # main-thread share of the snow caps
		_plan()
	if _hide_hud:
		_hud_off()
	if _jobs.is_empty():
		return true
	_cam.make_current()
	if _f % 40 == 0:
		var job: Array = _jobs.pop_front()
		var path := "res://.tmp/shots/look_%s_%s.png" % [_tag, job[0]]
		var img := root.get_texture().get_image()
		img.save_png(path)
		print("LOOK ", path, _exposure_stats(img))
		if not _jobs.is_empty():
			_aim(_jobs[0])
	return false


func _plan() -> void:
	var life: Variant = _find(root, "CityLife")
	_cam = Camera3D.new()
	_cam.fov = 62.0
	(life.get_parent() as Node).add_child(_cam)
	var env: Variant = _find(root, "NightEnvironment")
	if env != null:
		var e: Environment = (env as WorldEnvironment).environment
		if _ssr:
			e.ssr_enabled = true
		for key: String in _env_overrides:
			e.set(key, _env_overrides[key])
	var pos: Array = life.lamps.layout.positions
	var arms: Array = life.lamps.layout.facings
	for k: int in _lamp_steps:
		var i: int = pos.size() * k / 7
		var lamp: Vector3 = pos[i]
		var arm: Vector3 = arms[i]
		var along := Vector3(-arm.z, 0.0, arm.x).normalized()
		var eye := lamp + arm * 3.0 - along * 6.0 + Vector3.UP * 2.3
		_jobs.append(["strasse%d" % k, eye, eye + along * 30.0 + Vector3.UP * 3.5])
		# Close-up: from the sidewalk behind the lamp down onto the kerb edge.
		var low := lamp - arm * 1.6 - along * 2.2 + Vector3.UP * 1.5
		_jobs.append(["nah%d" % k, low, lamp + arm * 0.9 + along * 1.5 - Vector3.UP * 0.2])
	var box: int = (life.lamps.layout.kinds as Array).find(LampLayout.Kind.BOX)
	if box >= 0:
		var side: Vector3 = arms[box]
		var run := Vector3(-side.z, 0.0, side.x).normalized()
		var at: Vector3 = pos[box] + side * 2.5 - run * 5.0 + Vector3.UP * 1.9
		_jobs.append(["kasten", at, pos[box] + run * 6.0 + Vector3.UP * 3.0])
		# Roof edges seen from slightly above (snow caps, overhang).
		var roof: Vector3 = pos[box] + side * 2.5 - run * 4.0 + Vector3.UP * 11.0
		_jobs.append(["dach", roof, pos[box] + run * 14.0 + side * 4.0 + Vector3.UP * 6.0])
	var mid: Vector3 = pos[pos.size() / 2]
	_jobs.append(["hoch", mid + Vector3(8.0, 6.0, 8.0), mid + Vector3(-20.0, 10.0, -20.0)])
	var center: Vector3 = pos[box] if box >= 0 else mid
	_jobs.append(["vogel", center + Vector3(70.0, 85.0, 70.0), center])
	_aim(_jobs[0])


func _aim(job: Array) -> void:
	_cam.position = job[1]
	_cam.look_at(job[2])


## Hides every CanvasItem of the HUD layer (the layer itself hides no children).
func _hud_off() -> void:
	var hud: Variant = _find(root, "Hud")
	if hud == null:
		return
	for c: Node in (hud as Node).get_children():
		if c is CanvasItem:
			(c as CanvasItem).visible = false


func _find(n: Node, name: String) -> Variant:
	if n.name == name:
		return n
	for c: Node in n.get_children():
		var r: Variant = _find(c, name)
		if r != null:
			return r
	return null


## " blown=<percent> mean=<0..1>" over every second pixel.
func _exposure_stats(img: Image) -> String:
	var blown := 0
	var count := 0
	var sum := 0.0
	for y: int in range(0, img.get_height(), 2):
		for x: int in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			count += 1
			sum += c.get_luminance()
			if c.r >= 0.94 and c.g >= 0.94 and c.b >= 0.94:
				blown += 1
	return " blown=%.2f%% mean=%.3f" % [100.0 * blown / count, sum / count]
