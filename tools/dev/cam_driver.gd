extends SceneTree
## Kamera-Treiber: Welt laden, Kamera auf Ansichten setzen, Screenshots.

const SHOT_DIR: String = ".gyro_tmp/shots/"
## Sichtfeld für Vergleichs-Screenshots: 48 wie im Mockup, nicht 75 wie im Spiel.
const COMPARE_FOV: float = 48.0
var _frames: int = 0
var _views: Array = []


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	# Format je Ansicht: name:yaw:pitch:distance:tx:ty:tz
	for arg: String in args:
		_views.append(arg.split(":"))
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	var index: int = _frames / 60 - 1
	if _frames % 60 == 0 and index >= 0 and index < _views.size() + 1:
		if index > 0:
			var prev: PackedStringArray = _views[index - 1]
			root.get_texture().get_image().save_png(SHOT_DIR + prev[0] + ".png")
		if index < _views.size():
			var v: PackedStringArray = _views[index]
			var cam: Camera3D = current_scene.find_child("Camera3D", true, false) as Camera3D
			cam.set("yaw", float(v[1]))
			cam.set("pitch", float(v[2]))
			cam.set("distance", float(v[3]))
			cam.set("target", Vector3(float(v[4]), float(v[5]), float(v[6])))
			cam.set("_idle", -1000.0)
			cam.set("fov", COMPARE_FOV)
	return _frames > (_views.size() + 1) * 60
