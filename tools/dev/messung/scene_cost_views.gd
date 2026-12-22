extends RefCounted
## Fixed situations for `scene_cost.gd`: the player stands or drives where the picture is taken,
## so people, traffic and lamps are those a player would see there.

const NAMES: Array[String] = ["innenstadt", "fahrt", "figuren", "fluss", "hoehe"]
## Player position (xz), camera, look-at point.
const POSES := {
	"innenstadt": [Vector2(40, -34), Vector3(37, 3.2, -28), Vector3(88, 9, -154)],
	"figuren": [Vector2(88, -128), Vector3(80, 2.4, -122), Vector3(96, 1.5, -165)],
	"fluss": [Vector2(-30, -470), Vector3(-30, 1.7, -470), Vector3(20, 0, -540)],
	"hoehe": [Vector2(0, 22), Vector3(-40, 60, 110), Vector3(60, 5, -150)],
}
## Driving speed (m/s) and seconds until people and traffic have settled around the player.
const SPEED := 14.0
const SETTLE := 6.0

var _scene: Node
var _modes: PlayerModeSwitch
var _drive: DriveController
var _cam := Camera3D.new()
var _route: PackedVector3Array = []
var _leg := 0
var _along := 0.0
var _driving := false


func _init(scene: Node) -> void:
	_scene = scene
	_modes = scene.get_node("PlayerModeSwitch") as PlayerModeSwitch
	_drive = scene.get_node("DriveController") as DriveController
	_cam.name = "MessKamera"
	scene.get_node("PixelViewport/SubViewport/Scene3D").add_child(_cam)


func enter(view: String) -> void:
	if view == "fahrt":
		_start_drive()
	else:
		var pose: Array = POSES[view]
		_modes.put(pose[0], 0.0, PlayerModeSwitch.Mode.FUSS)
		_cam.fov = Settings.data.graphics.fov
		_cam.far = ViewRanges.camera_far(Settings.data.graphics.view_distance)
		var ground := _ground(pose[0])
		var up := Vector3.UP * ground
		_cam.look_at_from_position((pose[1] as Vector3) + up, (pose[2] as Vector3) + up)
		_cam.make_current()
	var end := Time.get_ticks_msec() + int(SETTLE * 1000.0)
	while Time.get_ticks_msec() < end:
		tick(1.0 / 60.0)
		await _scene.get_tree().process_frame


func _ground(at: Vector2) -> float:
	var life := _scene.find_child("CityLife", true, false) as CityLife
	return life.road.ground_at(at.x, at.y)


func leave() -> void:
	if _driving:
		_driving = false
		_drive.release(false)


## Sits in the first AI car and follows the longest street back and forth.
func _start_drive() -> void:
	var streets := _scene.find_child("Streets", true, false) as StreetBuilder
	var best := 0.0
	for r: StreetPlanData.Poly in streets.plan.roads:
		var length := StreetMesher.path_length(r.points)
		if length > best:
			best = length
			_route = PackedVector3Array(r.points)
	var life := _scene.find_child("CityLife", true, false) as CityLife
	_drive.start(life.vehicles.vehicles[0])
	_leg = 0
	_along = 0.0
	_driving = true


func tick(delta: float) -> void:
	if not _driving or _drive.car == null:
		return
	_along += SPEED * minf(delta, 0.1)
	while _along > _route[_leg].distance_to(_route[_leg + 1]):
		_along -= _route[_leg].distance_to(_route[_leg + 1])
		_leg += 1
		if _leg >= _route.size() - 1:
			_route.reverse()
			_leg = 0
	var at := _route[_leg].move_toward(_route[_leg + 1], _along)
	var dir := _route[_leg + 1] - _route[_leg]
	_drive.car.place(Vector2(at.x, at.z), atan2(dir.x, dir.z))
