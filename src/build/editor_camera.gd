class_name EditorCamera
extends Camera3D
## Oblique top view (basis of [BuildCamera]): WASD/arrows or middle mouse button
## pan, mouse wheel zooms, Q/E rotate the view.

const MIN_HEIGHT := 25.0
const MAX_HEIGHT := 900.0
const PITCH := -60.0
const PAN_SPEED := 1.2

var target := Vector2.ZERO
var height := 220.0
var yaw := 0.0


func _ready() -> void:
	far = 4000.0
	fov = 50.0
	_apply()


func _process(delta: float) -> void:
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
		target += move.rotated(-deg_to_rad(yaw)) * height * PAN_SPEED * delta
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
		target -= mm.relative.rotated(-deg_to_rad(yaw)) * scale
		_apply()
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_Q:
			yaw -= 45.0
			_apply()
		elif key.physical_keycode == KEY_E:
			yaw += 45.0
			_apply()


## Sets the camera from target, height and view angle.
func _apply() -> void:
	rotation_degrees = Vector3(PITCH, -yaw, 0.0)
	var back := height / tan(deg_to_rad(-PITCH))
	var offset := Vector2(0.0, back).rotated(-deg_to_rad(yaw))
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
