extends SceneTree
## Pictures of reported places: puts the player's figure at map coordinates (as the HUD
## shows them) and looks past it from behind, like in the game. Same spots before and
## after a change. Writes .tmp/shots/orte_<tag>_<name>.png and prints brightness figures.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/bilder/orte_shot.gd tag=vorher wetter=schnee
## `gfx=ultra` (default) takes the ultra preset with glow 2 and full fog, `gfx=normal` the
## defaults. `nur=a,b` limits the places, `rundum=1` shoots each place in four directions,
## `kamera=name:x:y:z:yaw:pitch` adds a free camera near the last place, `gesicht=0`
## skips the monitor face from the front, `licht=1` adds a work light that
## shows the ground. Dynamically typed (autoloads).

## Name -> [x, z, yaw (degrees, 0 = north/-z, clockwise), pitch (degrees)].
const PLACES := {
	"hotel": [259.6, 541.7, 180.0, 5.0],
	"zeile": [265.0, 548.6, 180.0, 8.0],
	"kreuzung": [179.4, 174.2, 0.0, 8.0],
	"gasse": [715.0, 661.8, 180.0, 2.0],
	"diner": [245.3, 438.6, 270.0, 4.0],
	"buero": [177.1, 270.1, 270.0, 6.0],
	"rand": [421.4, -88.5, 180.0, 0.0],
	"schrift": [167.3, 176.7, 180.0, 25.0],
	"platz": [579.0, 528.0, 180.0, 8.0],
}
const WARM := 700
const SETTLE := 90
const FACE_DISTANCES: Array[float] = [2.5, 5.0, 10.0, 20.0]

var _tag := "jetzt"
var _around := false
var _faces := true
var _ultra := true
var _light := 0.0
var _only: PackedStringArray = []
var _jobs: Array[Array] = []
var _free: Array[Array] = []
var _frame := 0
var _next := WARM
var _aimed := false
var _cam: Camera3D
var _modes: Node


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		if kv.size() != 2:
			continue
		match kv[0]:
			"tag":
				_tag = kv[1]
			"wetter":
				Engine.set_meta(&"weather_forced", kv[1])
			"rundum":
				_around = kv[1] == "1"
			"gesicht":
				_faces = kv[1] == "1"
			"gfx":
				_ultra = kv[1] == "ultra"
			"licht":
				_light = float(kv[1])
			"kamera":
				var v := kv[1].split(":")
				var at := Vector3(float(v[1]), float(v[2]), float(v[3]))
				_free.append([v[0], at.x, at.z, float(v[4]), float(v[5]), 0.0, at])
			"nur":
				_only = kv[1].split(",")
	for name: String in PLACES:
		if not _only.is_empty() and not _only.has(name):
			continue
		var p: Array = PLACES[name]
		for turn: int in 4 if _around else 1:
			var yaw := int(p[2]) + turn * 90
			_jobs.append(["%s_%d" % [name, yaw % 360], p[0], p[1], yaw, p[3], 0.0])
	if _faces:
		for d: float in FACE_DISTANCES:
			_jobs.append(["gesicht_%dm" % int(d), 421.4, -88.5, 0.0, 0.0, d])
	_jobs.append_array(_free)
	# The first pictures may still show the start apartment.
	for i: int in 2:
		_jobs.push_front(["anlauf"] + _jobs[0].slice(1))
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	_apply_graphics()
	change_scene_to_file("res://src/world/world.tscn")


func _apply_graphics() -> void:
	var settings: Node = root.get_node("Settings")
	var g: Variant = settings.data.graphics
	GraphicsPresets.apply(
		SettingsOptions.Preset.ULTRA if _ultra else SettingsOptions.Preset.HIGH, g
	)
	g.glow = 2.0 if _ultra else 1.0
	g.fog = 1.0 if _ultra else 0.4
	settings.commit(&"graphics")


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < _next:
		return false
	if _jobs.is_empty():
		return true
	if _cam == null:
		_modes = current_scene.get_node("PlayerModeSwitch")
		_cam = Camera3D.new()
		_cam.fov = 75.0
		current_scene.find_child("Scene3D", true, false).add_child(_cam)
		(current_scene.find_child("Hud", true, false) as CanvasLayer).visible = false
		if _light > 0.0:
			var sun := DirectionalLight3D.new()
			sun.light_energy = _light
			sun.rotation_degrees = Vector3(-70.0, 30.0, 0.0)
			_cam.get_parent().add_child(sun)
	if not _aimed:
		_aim(_jobs[0])
		_next = _frame + SETTLE
	else:
		_shoot(_jobs.pop_front())
	_aimed = not _aimed
	return false


func _aim(job: Array) -> void:
	var yaw := -deg_to_rad(float(job[3]))
	if job.size() > 6:
		_cam.position = job[6]
		_cam.rotation = Vector3(deg_to_rad(float(job[4])), yaw, 0.0)
		return
	_modes.put(Vector2(job[1], job[2]), yaw, 1)
	var at: Vector3 = _modes.avatar.global_position
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var face_m: float = job[5]
	if face_m > 0.0:
		var front: Vector3 = _modes.avatar.global_basis.z.normalized()
		_cam.position = at + front * face_m + Vector3.UP * 1.6
		_cam.look_at(at + Vector3.UP * 1.45)
	else:
		_cam.position = at - ahead * 5.0 + Vector3.UP * 2.3
		_cam.look_at(
			_cam.position + ahead + Vector3.UP * tan(deg_to_rad(float(job[4]))), Vector3.UP
		)
	_cam.make_current()


func _shoot(job: Array) -> void:
	var img := root.get_texture().get_image()
	img.save_png("res://.tmp/shots/orte_%s_%s.png" % [_tag, job[0]])
	img.resize(160, 90, Image.INTERPOLATE_LANCZOS)
	var lum: Array[float] = []
	for y: int in 90:
		for x: int in 160:
			lum.append(img.get_pixel(x, y).get_luminance())
	lum.sort()
	var sum: float = lum.reduce(func(a: float, b: float) -> float: return a + b, 0.0)
	print(
		(
			"ORT %s %s mean=%.3f median=%.3f p90=%.3f draw=%d gpu_fps=%d"
			% [
				_tag,
				job[0],
				sum / lum.size(),
				lum[lum.size() / 2],
				lum[lum.size() * 9 / 10],
				RenderingServer.get_rendering_info(
					RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
				),
				int(Engine.get_frames_per_second()),
			]
		)
	)
