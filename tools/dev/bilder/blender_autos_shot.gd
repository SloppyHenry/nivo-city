extends SceneTree
## Close-up images of the Blender AI cars in the city, one per type, plus the
## draw calls with all cars hidden vs. shown. Needs a window.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/bilder/blender_autos_shot.gd
## Result: `.tmp/shots/blender_auto_<typ>.png` and "AUTO …" lines.

const WARM := 600
## Camera: distance, height and side offset relative to the car (car frame).
const CAM_OFFSET := Vector3(4.5, 2.2, 6.5)

var _frames := 0
var _cam := Camera3D.new()
var _queue: Array = []
var _wait := 0


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 60:
		var scene := current_scene.find_child("Scene3D", true, false) as Node3D
		scene.add_child(_cam)
		_cam.make_current()
	if _frames < WARM:
		return false
	if _frames == WARM:
		_pick_cars()
		return false
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			_shoot()
		return false
	if _queue.is_empty():
		return true
	_aim(_queue[0] as Node3D)
	_wait = 20
	return false


## One car per type, closest to the map centre.
func _pick_cars() -> void:
	var life := current_scene.find_child("CityLife", true, false)
	var seen := {}
	for car: Node3D in life.get("vehicles").get("vehicles"):
		var typ: StringName = car.get("typ")
		if not seen.has(typ) and car.get("model") != null:
			seen[typ] = car
	_queue = seen.values()
	print("AUTO typen=%d" % _queue.size())


func _aim(car: Node3D) -> void:
	var xf := car.global_transform
	var eye := xf * CAM_OFFSET
	_cam.look_at_from_position(eye, car.global_position + Vector3.UP * 0.8)
	car.process_mode = Node.PROCESS_MODE_DISABLED


func _shoot() -> void:
	var car: Node3D = _queue.pop_front()
	var typ: StringName = car.get("typ")
	var laenge: float = car.get("model").get("laenge_m")
	var info := RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	print(
		(
			"AUTO %s laenge=%.2f draw_calls_frame=%d"
			% [typ, laenge, RenderingServer.get_rendering_info(info)]
		)
	)
	root.get_texture().get_image().save_png(".tmp/shots/blender_auto_%s.png" % typ)
	car.process_mode = Node.PROCESS_MODE_INHERIT
