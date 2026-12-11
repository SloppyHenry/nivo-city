class_name AvatarCamera
extends Node3D
## Preview camera: moves smoothly to the body region being edited.
## Independently of that, the mouse wheel zooms out smoothly up to the full-body view.

const DURATION := 0.7
const ZOOM_STEP := 0.15
const ZOOM_SPEED := 8.0
## Full-body view the mouse wheel zooms out to.
const FULL_TARGET := Vector3(0.0, 0.9, 0.0)
const FULL_DISTANCE := 6.0

## Focus point and distance of the selected region (tweened).
var focus_target: Vector3 = FULL_TARGET
var focus_distance: float = FULL_DISTANCE
var camera: Camera3D
var _zoom: float = 0.0
var _zoom_goal: float = 0.0
var _tween: Tween


func _init() -> void:
	camera = Camera3D.new()
	camera.fov = 35.0
	camera.current = true
	add_child(camera)


## Looks at [param target] from [param distance] meters, slightly from above; resets the zoom.
func focus(target: Vector3, distance: float, instant: bool = false) -> void:
	_zoom_goal = 0.0
	if _tween:
		_tween.kill()
	if instant:
		focus_target = target
		focus_distance = distance
		_zoom = 0.0
		_update()
		return
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(
		Tween.EASE_IN_OUT
	)
	_tween.tween_property(self, "focus_target", target, DURATION)
	_tween.tween_property(self, "focus_distance", distance, DURATION)


## Mouse wheel: positive = out, negative = back into the region.
func zoom_by(steps: float) -> void:
	_zoom_goal = clampf(_zoom_goal + steps * ZOOM_STEP, 0.0, 1.0)


func _process(delta: float) -> void:
	_zoom = lerpf(_zoom, _zoom_goal, minf(1.0, delta * ZOOM_SPEED))
	_update()


func _update() -> void:
	var dist: float = maxf(focus_distance, lerpf(focus_distance, FULL_DISTANCE, _zoom))
	position = focus_target.lerp(FULL_TARGET, _zoom if focus_distance < FULL_DISTANCE else 0.0)
	camera.position = Vector3(0.0, dist * 0.12, dist)
	if camera.is_inside_tree():
		camera.look_at(global_position)
