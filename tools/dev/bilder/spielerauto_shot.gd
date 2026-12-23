extends SceneTree
## Player car (GLB) in the city: takes over an AI car, drives, brakes and steers;
## images from behind (brake light), from the side (steered front wheels). Needs a window.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/bilder/spielerauto_shot.gd
## Result: `.tmp/shots/spielerauto_<name>.png` and "SPIELERAUTO …" lines.
## Dynamic types only: static ones compile before the autoloads in -s mode.

const START := 400
## Frame -> [name, throttle, steer, brake, camera offset in the car frame, look height].
const STEPS := [
	[150, "", 1.0, 0.0, false, Vector3.ZERO, 0.0],
	[12, "bremsen", 0.0, 0.0, true, Vector3(0.0, 1.6, -6.0), 0.6],
	[40, "lenken", 0.3, -1.0, false, Vector3(4.0, 1.4, 3.0), 0.4],
]

var _f := 0
var _drive: Node = null
var _car: Node3D = null
var _cam := Camera3D.new()
var _step := 0
var _left := 0
var _busy := false


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


func _physics_process(_delta: float) -> bool:
	_f += 1
	if _f < START:
		return false
	if _car == null:
		return _spawn()
	if _busy:
		return false
	if _step >= STEPS.size():
		return true
	var s: Array = STEPS[_step]
	_car.call("drive", 1.0 / 60.0, s[2], s[3], s[4])
	_left -= 1
	if _left > 0:
		return false
	_step += 1
	if _step < STEPS.size():
		_left = int(STEPS[_step][0])
	if str(s[1]) != "":
		_shoot(s)
	return false


func _spawn() -> bool:
	_drive = current_scene.get_node_or_null("DriveController")
	var city: Node = current_scene.find_child("CityLife", true, false)
	var cars: Array = city.get("vehicles").get("vehicles")
	_drive.call("start", cars[0])
	_car = _drive.get("car")
	_car.set_physics_process(false)
	PhoneProp.mount(_car, {"modell": "smartphone", "farbe": "#ff2fd0"})
	(_car.get_parent() as Node).add_child(_cam)
	_left = int(STEPS[0][0])
	print("SPIELERAUTO anker=%s" % _car.get_meta(&"handy_anker"))
	return false


func _shoot(s: Array) -> void:
	_busy = true
	var xf := _car.global_transform
	var eye: Vector3 = xf * (s[5] as Vector3)
	var target := _car.global_position + Vector3.UP * float(s[6])
	_cam.look_at_from_position(eye, target)
	_cam.make_current()
	await process_frame
	await process_frame
	var parts: Object = _car.get("parts")
	var brake: Node3D = (parts.get("brake_lights") as Array)[0]
	print(
		(
			"SPIELERAUTO %s bremslicht=%s speed=%.1f"
			% [s[1], brake.visible, _car.get("physics").get("speed")]
		)
	)
	root.get_texture().get_image().save_png(".tmp/shots/spielerauto_%s.png" % s[1])
	_busy = false
