class_name EditorCamera
extends Camera3D
## Oblique top view (basis of [BuildCamera]): WASD/arrows or middle mouse button
## pan, mouse wheel zooms, Q/E turn the view smoothly by 45°.

const MIN_HEIGHT := 25.0
const MAX_HEIGHT := 900.0
const PITCH := -60.0
const PAN_SPEED := 1.2

var target := Vector2.ZERO
var height := 220.0
var yaw := 0.0
## Angle that [member yaw] glides toward (Q/E, gamepad).
var yaw_goal := 0.0

const TURN_RATE := 9.0


func _ready() -> void:
	far = 4000.0
	fov = 50.0
	_apply()


func _process(delta: float) -> void:
	if not is_equal_approx(yaw, yaw_goal):
		yaw = lerpf(yaw, yaw_goal, 1.0 - exp(-TURN_RATE * delta))
		if absf(yaw - yaw_goal) < 0.05:
			yaw = yaw_goal
		_apply()
	var move := Vector2(
		Input.get_axis(&"ui_left", &"ui_right"), Input.get_axis(&"ui_up", &"ui_down")
	)
	if Input.is_physical_key_pressed(KEY_A):
		move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		move.x += 1.0
	if Input.is_physical_key_pressed(KEY_W):
		move.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		move.y += 1.0
	if move != Vector2.ZERO:
		target += view_dir(move) * height * PAN_SPEED * delta
		_apply()


func _unhandled_input(event: InputEvent) -> void:
	handle_input(event)


## Handles input (public so the build mode can feed it in from outside).
func handle_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed:
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			height = maxf(height / 1.15, MIN_HEIGHT)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			height = minf(height * 1.15, MAX_HEIGHT)
		_apply()
	var mm := event as InputEventMouseMotion
	if mm != null and mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		var scale := height / 400.0
		target -= view_dir(mm.relative) * scale
		_apply()
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_Q:
			turn(-45.0)
		elif key.physical_keycode == KEY_E:
			turn(45.0)


## Starts a smooth turn by [delta] degrees (adds up when pressed repeatedly).
func turn(delta: float) -> void:
	yaw_goal += delta


## Screen direction [v] (x right, y down) as a ground direction for the current view.
func view_dir(v: Vector2) -> Vector2:
	return v.rotated(deg_to_rad(yaw))


## Sets the camera from target, height and view angle.
func _apply() -> void:
	rotation_degrees = Vector3(PITCH, -yaw, 0.0)
	var back := height / tan(deg_to_rad(-PITCH))
	var offset := view_dir(Vector2(0.0, back))
	position = Vector3(target.x + offset.x, height, target.y + offset.y)


## Intersection of the mouse ray with the ground (y = 0); null if there is none.
## [screen]: viewport position as `event.position` provides it.
func ground_point(screen: Vector2) -> Variant:
	var from := project_ray_origin(screen)
	var dir := project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return null
	var t := -from.y / dir.y
	if t < 0.0:
		return null
	var hit := from + dir * t
	return Vector2(hit.x, hit.z)
