class_name ShaderWarmup
extends Node
## Zeichnet hinter dem Ladebildschirm alles einmal aus vielen Blickwinkeln, damit Shader,
## Pipelines und Mesh-Daten vor dem ersten spielbaren Bild bereitliegen: eine eigene Kamera
## kreist nah, mittel und hoch um den Startpunkt, danach gilt wieder die Spielkamera.

signal done

## (Höhe, Abstand) je Ring in m: Straße, Dächer, Übersicht, ganze Karte.
const RINGS: Array[Vector2] = [
	Vector2(3.0, 20.0), Vector2(30.0, 90.0), Vector2(130.0, 260.0), Vector2(600.0, 500.0)
]
const YAWS := 6
## Bilder je Blickwinkel.
const HOLD := 2
const FAR := 4000.0

## Anteil 0..1 der gezeigten Blickwinkel.
var progress := 0.0

var _cam := Camera3D.new()
var _back: Camera3D
var _focus := Vector3.ZERO
var _frame := 0


## [param scene]: Elternknoten im 3D-Viewport; [param focus]: Mitte der Kreise.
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
