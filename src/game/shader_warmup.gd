class_name ShaderWarmup
extends Node
## Draws everything once from many angles behind the loading screen so shaders,
## pipelines and mesh data are ready before the first playable frame: a separate camera
## circles close, mid and high around the start point; afterwards the game camera applies again.

signal done

## (Height, distance) per ring in m: street, roofs, overview, whole map.
const RINGS: Array[Vector2] = [
	Vector2(3.0, 20.0), Vector2(30.0, 90.0), Vector2(130.0, 260.0), Vector2(600.0, 500.0)
]
const YAWS := 6
## Bilder je Blickwinkel.
const HOLD := 2
const FAR := 4000.0

## Fraction 0..1 of the angles shown.
var progress := 0.0

var _cam := Camera3D.new()
var _back: Camera3D
var _focus := Vector3.ZERO
var _frame := 0


## [param scene]: parent node in the 3D viewport; [param focus]: center of the circles.
func start(scene: Node3D, focus: Vector3) -> void:
	_focus = focus
	_back = scene.get_viewport().get_camera_3d()
	_cam.far = FAR
	_cam.fov = 80.0
	scene.add_child(_cam)
	_aim(0)
	_cam.make_current()


func _process(_delta: float) -> void:
	if not _cam.is_inside_tree():
		return
	_frame += 1
	var views := RINGS.size() * YAWS
	var view := _frame / HOLD
	progress = minf(float(view) / views, 1.0)
	if view < views:
		_aim(view)
		return
	_cam.queue_free()
	if is_instance_valid(_back):
		_back.make_current()
	set_process(false)
	done.emit()


func _aim(view: int) -> void:
	var ring := RINGS[view / YAWS]
	var yaw := TAU * float(view % YAWS) / YAWS
	var off := Vector3(sin(yaw) * ring.y, ring.x, cos(yaw) * ring.y)
	_cam.look_at_from_position(_focus + off, _focus + Vector3(0.0, 2.0, 0.0))
