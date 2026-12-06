extends SceneTree
## Image pairs "all near" / "all far" in the same camera and an image series across the
## switching boundary. Needs a window.
##   godot --path . --audio-driver Dummy --resolution 1280x720 --script tools/dev/bilder/lod_bilder.gd
## Result: `.tmp/shots/lod_<pose>_{nah,fern}.png` and `lod_fahrt_<m>.png`.

const SHOT_DIR := ".tmp/shots/"
const WARM := 300
## Name -> [yaw, pitch, Abstand, Ziel].
const POSES := {
	"strasse": [0.4, 0.75, 330.0, Vector3.ZERO],
	"mitte": [2.2, 0.65, 360.0, Vector3(40.0, 0.0, -60.0)],
	"uebersicht": [-1.2, 0.8, 420.0, Vector3.ZERO],
}
## Camera distances of the series (m): out across the boundary and back.
const DRIVE: Array[float] = [250.0, 270.0, 285.0, 300.0, 315.0, 340.0, 315.0, 285.0, 260.0]

var _frames := 0
var _jobs: Array[Array] = []
var _at := 0
var _wait := 0
var _cam: Camera3D
var _scene: Node3D


func _initialize() -> void:
	for name: String in POSES:
		for far: bool in [false, true]:
			_jobs.append([name, far])
	for i: int in DRIVE.size():
		_jobs.append(["fahrt_%d_%dm" % [i, int(DRIVE[i])], DRIVE[i]])
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < WARM:
		return false
	if _frames == WARM:
		_scene = current_scene.find_child("Scene3D", true, false) as Node3D
		_cam = _scene.get_node("Camera3D") as Camera3D
		paused = true
		_prepare()
		return false
	_wait -= 1
	if _wait > 0:
		return false
	var job := _jobs[_at]
	# Draw even when the window is covered (image and counters would otherwise be stale).
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(SHOT_DIR + _name(job) + ".png")
	var info := RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	print("LODBILD %s draw_calls=%d" % [_name(job), RenderingServer.get_rendering_info(info)])
	_at += 1
	if _at >= _jobs.size():
		return true
	_prepare()
	return false


static func _name(job: Array) -> String:
	if job[1] is bool:
		return "lod_%s_%s" % [job[0], "fern" if job[1] else "nah"]
	return "lod_" + String(job[0])


func _prepare() -> void:
	var job := _jobs[_at]
	var lod := _scene.get_node("Buildings").get_child(0, true) as LodSwitch
	var pose: Array = POSES.get(job[0], POSES["strasse"])
	var distance: float = pose[2] if job[1] is bool else job[1]
	var yaw: float = pose[0]
	var pitch: float = pose[1]
	var flat := Vector3(sin(yaw), 0.0, cos(yaw)) * cos(pitch)
	var target: Vector3 = pose[3]
	_cam.look_at_from_position(target + (flat + Vector3.UP * sin(pitch)) * distance, target)
	if job[1] is bool:
		lod.force(job[1])
	else:
		lod.update(_cam.global_position)
	_wait = 8
