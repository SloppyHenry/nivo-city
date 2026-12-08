extends SceneTree
## Images of the Kölner Dom at the U-shaped street next to the main station
## (Neontal map), from a free camera (name, eye, look-at point).
## Needs a window.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/bilder/koelner_dom_shot.gd
## Measures each pose like `perf_driver.gd raw pop:160:60` (VSync off, 160 citizens,
## 60 cars, mean over [constant MEASURE] frames); pose "weg" has the Dom behind the camera.
## Result: `.tmp/shots/dom_<pose>.png` and "DOM …" lines.

const WARM := 600
const HOLD := 60
const MEASURE := 240
## Dom center (map koeln_kirchen/koelner_dom entry) and the head of the U.
const DOM := Vector3(114, 0, 505)
const POSES := [
	["strasse", Vector3(295, 1.7, 505), Vector3(114, 45, 505)],
	["strasse_nah", Vector3(222, 1.7, 518), Vector3(114, 70, 505)],
	["oben", Vector3(175, 150, 600), Vector3(150, 0, 505)],
	["schraeg", Vector3(330, 70, 640), Vector3(140, 40, 505)],
	["weg", Vector3(222, 1.7, 505), Vector3(400, 1.7, 505)],
]

var _frames := 0
var _i := 0
var _wait := 0
var _cam := Camera3D.new()
var _count := 0
var _t0 := 0


func _initialize() -> void:
	var cfg: Resource = load("res://resources/config/city_config_default.tres")
	cfg.set("max_citizens", 160)
	cfg.set("max_vehicles", 60)
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _frames < WARM:
		return false
	if _frames == WARM:
		DirAccess.make_dir_recursive_absolute(".tmp/shots")
		current_scene.find_child("Scene3D", true, false).add_child(_cam)
		_cam.far = 4000.0
		_cam.make_current()
		var dom := current_scene.find_children("*koelner_dom*", "", true, false)
		print("DOM nodes=%d" % dom.size())
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			_count = MEASURE
			_t0 = Time.get_ticks_usec()
		return false
	if _count > 0:
		_count -= 1
		if _count == 0:
			_shoot(float(Time.get_ticks_usec() - _t0) / 1000.0 / MEASURE)
			_i += 1
		return false
	if _i >= POSES.size():
		return true
	_aim(POSES[_i])
	_wait = HOLD
	return false


func _aim(pose: Array) -> void:
	_cam.look_at_from_position(pose[1], pose[2])


func _shoot(ms: float) -> void:
	var name: String = POSES[_i][0]
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print(
		"DOM %s ms/frame=%.2f fps=%.1f calls=%d primitives=%d" % [name, ms, 1000.0 / ms, dc, prims]
	)
	root.get_texture().get_image().save_png(".tmp/shots/dom_%s.png" % name)
