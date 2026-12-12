class_name HomeEditorCamera
extends Camera3D
## Oblique room camera matching [EditorCamera]:
## Q/E orbit smoothly by 90°, right-mouse drags orbit, wheel/trackpad/+/- zoom in steps,
## WASD or middle-mouse pans within the room bounds.

const MIN_DIST := 3.5
const BASE_MAX_DIST := 28.0
const PITCH := -48.0
const PAN_SPEED := 5.5
const ORBIT_SENS := 0.35
const TURN_RATE := 9.0
const ZOOM_RATE := 14.0
## Discrete zoom multipliers relative to the room's default framing distance.
const ZOOM_STEPS: Array[float] = [0.45, 0.62, 0.80, 1.0, 1.30, 1.65, 2.15]

var target := Vector3.ZERO
var dist := 8.5
var yaw := 45.0
var yaw_goal := 45.0
var _vis_dist := 8.5
var _base_dist := 8.5
var _max_dist := BASE_MAX_DIST
var _zoom_idx := 3
var _bounds := Vector2(5.0, 7.0)
var _origin := Vector3.ZERO


func setup(room: InteriorRoom, room_size: Vector2) -> void:
	_bounds = room_size * 0.5
	_origin = room.global_position
	target = _origin + Vector3(0.0, 0.5, 0.0)
	_max_dist = maxf(BASE_MAX_DIST, room_size.length() * 2.2)
	_base_dist = clampf(room_size.length() * 1.05, 6.0, _max_dist * 0.6)
	_zoom_idx = 3
	dist = _dist_for_step(_zoom_idx)
	_vis_dist = dist
	yaw = 45.0
	yaw_goal = 45.0
	fov = 45.0
	near = 0.1
	far = 160.0
	_apply()


## Smoothly turns the camera by [param delta_deg] (e.g. -90° for Q, +90° for E).
func turn(delta_deg: float) -> void:
	yaw_goal += delta_deg


## Resets pan target & default framing distance to the center of the room.
func reset_view() -> void:
	target = _origin + Vector3(0.0, 0.5, 0.0)
	_zoom_idx = 3
	dist = _dist_for_step(_zoom_idx)
	yaw_goal = 45.0
	_apply()


## Steps the zoom in ([param delta] < 0) or out ([param delta] > 0) along [constant ZOOM_STEPS].
func zoom_step(delta: int) -> void:
	_zoom_idx = clampi(_zoom_idx + delta, 0, ZOOM_STEPS.size() - 1)
	dist = _dist_for_step(_zoom_idx)


func _dist_for_step(idx: int) -> float:
	return clampf(_base_dist * ZOOM_STEPS[idx], MIN_DIST, _max_dist)


func _sync_zoom_index() -> void:
	var best_i := 0
	var best_d := INF
	for i: int in range(ZOOM_STEPS.size()):
		var d := absf(_dist_for_step(i) - dist)
		if d < best_d:
			best_d = d
			best_i = i
	_zoom_idx = best_i


func _process(delta: float) -> void:
	var dirty := false
	if not is_equal_approx(yaw, yaw_goal):
		yaw = lerpf(yaw, yaw_goal, 1.0 - exp(-TURN_RATE * delta))
		if absf(yaw - yaw_goal) < 0.05:
			yaw = yaw_goal
		dirty = true
	if not is_equal_approx(_vis_dist, dist):
		_vis_dist = lerpf(_vis_dist, dist, 1.0 - exp(-ZOOM_RATE * delta))
		if absf(_vis_dist - dist) < 0.02:
			_vis_dist = dist
		dirty = true
	var move := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A):
		move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		move.x += 1.0
	if Input.is_physical_key_pressed(KEY_W):
		move.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		move.y += 1.0
	if move != Vector2.ZERO:
		var dir := move.normalized().rotated(deg_to_rad(yaw))
		target.x += dir.x * PAN_SPEED * delta
		target.z += dir.y * PAN_SPEED * delta
		_clamp_target()
		dirty = true
	if dirty:
		_apply()


func handle_input(event: InputEvent) -> bool:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed:
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_step(-1)
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_step(1)
			return true
	var mag := event as InputEventMagnifyGesture
	if mag != null and mag.factor > 0.01:
		dist = clampf(dist / mag.factor, MIN_DIST, _max_dist)
		_sync_zoom_index()
		return true
	var pan := event as InputEventPanGesture
	if pan != null and absf(pan.delta.y) > 0.01:
		dist = clampf(dist * (1.0 + pan.delta.y * 0.08), MIN_DIST, _max_dist)
		_sync_zoom_index()
		return true
	var mm := event as InputEventMouseMotion
	if mm != null:
		if mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw += mm.relative.x * ORBIT_SENS
			yaw_goal = yaw
			_apply()
			return true
		if mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			var d := mm.relative.rotated(deg_to_rad(yaw)) * (_vis_dist * 0.0025)
			target.x -= d.x
			target.z -= d.y
			_clamp_target()
			_apply()
			return true
	return false


## Intersection of the screen ray with the horizontal plane `y = plane_y` (world coords).
func plane_hit(screen: Vector2, plane_y: float) -> Variant:
	var from := project_ray_origin(screen)
	var dir := project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return null
	var t := (plane_y - from.y) / dir.y
	if t < 0.0:
		return null
	return from + dir * t


func _clamp_target() -> void:
	target.x = clampf(target.x, _origin.x - _bounds.x, _origin.x + _bounds.x)
	target.z = clampf(target.z, _origin.z - _bounds.y, _origin.z + _bounds.y)


func _apply() -> void:
	var rad_p := deg_to_rad(-PITCH)
	var horiz := _vis_dist * cos(rad_p)
	var vert := _vis_dist * sin(rad_p)
	var off := Vector2(0.0, horiz).rotated(deg_to_rad(yaw))
	global_position = target + Vector3(off.x, vert, off.y)
	look_at(target, Vector3.UP)
