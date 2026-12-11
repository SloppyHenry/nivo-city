class_name DebugCamera
extends Camera3D
## Free orbit camera as in the look reference: it slowly circles by itself,
## mouse drag rotates, mouse wheel zooms, WASD moves the target,
## gamepad sticks too. All values are damped.

const START_TARGET := Vector3(0.0, 3.0, 0.0)
const START_YAW: float = 0.679
const START_PITCH: float = 0.688
const START_DISTANCE: float = 86.6
const MIN_PITCH: float = 0.094
const MAX_PITCH: float = 1.45
const MIN_DISTANCE: float = 6.0
const MAX_DISTANCE: float = 380.0
## Slow auto-rotation in rad/s once input stops.
const AUTO_ROTATE_SPEED: float = 0.037
## Seconds without input until the camera circles by itself.
const IDLE_DELAY: float = 3.0
const MOUSE_SENSITIVITY: float = 0.006
const ORBIT_SPEED: float = 1.6
## Panning in units per fraction of a second; times the distance, so it scales
## with the zoom.
const PAN_SPEED: float = 0.6
const ZOOM_STEP: float = 1.12
const ZOOM_SPEED: float = 1.5
## Pan factor while the space bar is held.
const BOOST: float = 4.0
## Trackpad: zoom per unit of swipe or pinch.
const PAN_GESTURE_ZOOM: float = 0.08
const DAMPING: float = 8.0
const NEAR_PLANE: float = 0.5
## Minimum camera height above the ground (y = 0).
const MIN_GROUND_CLEARANCE: float = 2.0
## Step size (m) of the wall search between target and camera.
const WALL_STEP: float = 1.5
## Pitch step (rad) of the search over buildings and how quickly the lift follows.
const LIFT_STEP: float = 0.05
const LIFT_RATE: float = 3.0
## The lift sinks back more slowly than it rises, so the view does not bob.
const SINK_RATE: float = 0.8
## Look-ahead in the turning direction (rad, samples) so the lift starts before a
## building turns up between target and camera.
const LOOK_AHEAD_YAW: float = 0.35
const LOOK_AHEAD_SAMPLES: int = 3
## How quickly a shortened distance grows back (1/s).
const REACH_RATE: float = 1.5

var target: Vector3 = START_TARGET
var yaw: float = START_YAW
var pitch: float = START_PITCH
var distance: float = START_DISTANCE
var _cur_target: Vector3 = START_TARGET
var _cur_yaw: float = START_YAW
var _cur_pitch: float = START_PITCH
var _cur_distance: float = START_DISTANCE
var _idle: float = IDLE_DELAY
var _dragging: bool = false
## When false (e.g. editor preview), the camera never starts circling by itself.
var auto_rotate: bool = true
## Extra pitch (rad) that lifts the view over buildings in the way; damped.
var _lift: float = 0.0
## Current fraction of the distance left free by buildings; damped when growing.
var _reach_share: float = 1.0
## Buildings the camera moves in front of instead of looking into them; null = none.
var walls: FootprintGrid = null


## Enable the camera, apply the graphics options and set up the pose.
func _ready() -> void:
	near = NEAR_PLANE
	current = true
	Settings.changed.connect(_on_settings_changed)
	apply_settings()
	_update_transform()


## Moves the look-at target to [param at] without the damped flight.
func jump_to(at: Vector3) -> void:
	target = at
	_cur_target = at
	_cur_yaw = yaw
	_cur_pitch = pitch
	_cur_distance = distance
	_dragging = false
	_idle = 0.0
	if is_inside_tree():
		_update_transform()


## Take field of view and far clipping plane from the graphics options.
func apply_settings() -> void:
	fov = float(Settings.data.graphics.fov)
	far = ViewRanges.camera_far(Settings.data.graphics.view_distance)


## Only the graphics section affects the camera.
func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		apply_settings()


## Left mouse button drags, the wheel zooms; every input holds the camera.
func _unhandled_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_idle = 0.0
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance /= ZOOM_STEP
			_idle = 0.0
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance *= ZOOM_STEP
			_idle = 0.0
	_zoom_gesture(event)
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and _dragging:
		yaw -= motion.relative.x * MOUSE_SENSITIVITY
		pitch += motion.relative.y * MOUSE_SENSITIVITY
		_idle = 0.0
	_clamp()


## Trackpad gestures (macOS sends two-finger swipes instead of wheel clicks).
func _zoom_gesture(event: InputEvent) -> void:
	var pan: InputEventPanGesture = event as InputEventPanGesture
	if pan != null:
		distance *= exp(pan.delta.y * PAN_GESTURE_ZOOM)
		_idle = 0.0
	var mag: InputEventMagnifyGesture = event as InputEventMagnifyGesture
	if mag != null and mag.factor > 0.0:
		distance /= mag.factor
		_idle = 0.0


## Read input, run the auto-rotation and apply it damped.
func _process(delta: float) -> void:
	_read_actions(delta)
	if auto_rotate and _idle >= IDLE_DELAY:
		yaw += AUTO_ROTATE_SPEED * delta
	_idle += delta
	_clamp()
	var t: float = 1.0 - exp(-DAMPING * delta)
	_cur_target = _cur_target.lerp(target, t)
	_cur_yaw = lerpf(_cur_yaw, yaw, t)
	_cur_pitch = lerpf(_cur_pitch, pitch, t)
	_cur_distance = lerpf(_cur_distance, distance, t)
	_update_transform(delta)


## Apply keyboard, wheel and gamepad axes to target, angles and distance.
func _read_actions(delta: float) -> void:
	var pan := Input.get_vector("camera_left", "camera_right", "camera_forward", "camera_back")
	var orbit: Vector2 = (
		Input
		. get_vector(
			"camera_orbit_left",
			"camera_orbit_right",
			"camera_orbit_up",
			"camera_orbit_down",
		)
	)
	var zoom: float = Input.get_axis("camera_zoom_in", "camera_zoom_out")
	if pan != Vector2.ZERO or orbit != Vector2.ZERO or not is_zero_approx(zoom):
		_idle = 0.0
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var boost: float = BOOST if Input.is_physical_key_pressed(KEY_SPACE) else 1.0
	target += (right * pan.x - forward * pan.y) * PAN_SPEED * boost * distance * delta
	yaw -= orbit.x * ORBIT_SPEED * delta
	pitch += orbit.y * ORBIT_SPEED * delta
	distance *= exp(zoom * ZOOM_SPEED * delta)


## Clamp pitch and distance to the given limits.
func _clamp() -> void:
	pitch = clampf(pitch, MIN_PITCH, MAX_PITCH)
	distance = clampf(distance, MIN_DISTANCE, MAX_DISTANCE)


## Put the camera at the computed orbit position and look at the target.
func _update_transform(delta: float = 0.0) -> void:
	global_position = _camera_position(delta)
	look_at(_cur_target, Vector3.UP)


## The orbit position, at least MIN_GROUND_CLEARANCE above the ground. A building in
## the way first lifts the view (glides over the roofs), only then the distance shrinks.
func _camera_position(delta: float = 0.0) -> Vector3:
	var wanted := _cur_pitch
	for i: int in LOOK_AHEAD_SAMPLES + 1:
		var y := _cur_yaw + LOOK_AHEAD_YAW * float(i) / float(LOOK_AHEAD_SAMPLES)
		wanted = maxf(wanted, free_pitch(walls, _cur_target, y, _cur_pitch, _cur_distance))
	var lift := wanted - _cur_pitch
	if delta <= 0.0:
		_lift = lift
	else:
		var rate: float = LIFT_RATE if lift > _lift else SINK_RATE
		_lift = lerpf(_lift, lift, 1.0 - exp(-rate * delta))
	var p := _cur_pitch + _lift
	var reach := free_distance(walls, _cur_target, _cur_yaw, p, _cur_distance)
	var share := reach / _cur_distance if _cur_distance > 0.0 else 1.0
	if delta <= 0.0 or share < _reach_share:
		_reach_share = share
	else:
		_reach_share = lerpf(_reach_share, share, 1.0 - exp(-REACH_RATE * delta))
	var pos := orbit_position(_cur_target, _cur_yaw, p, _cur_distance * _reach_share)
	return clamp_above_ground(pos, MIN_GROUND_CLEARANCE)


## Smallest pitch from [param pitch_angle] up to MAX_PITCH with a free view to the full
## distance; MAX_PITCH if none is free.
static func free_pitch(
	grid: FootprintGrid, center: Vector3, yaw_angle: float, pitch_angle: float, radius: float
) -> float:
	var p := pitch_angle
	while p < MAX_PITCH:
		if free_distance(grid, center, yaw_angle, p, radius) >= radius:
			return p
		p += LIFT_STEP
	return MAX_PITCH


## Distance up to just before the first building on the way from target to camera
## (like a spring arm), at most [param radius].
static func free_distance(
	grid: FootprintGrid, center: Vector3, yaw_angle: float, pitch_angle: float, radius: float
) -> float:
	if grid == null:
		return radius
	var dir := orbit_position(Vector3.ZERO, yaw_angle, pitch_angle, 1.0)
	var d := WALL_STEP
	while d < radius:
		if grid.blocks(center + dir * d):
			return maxf(d - WALL_STEP, NEAR_PLANE)
		d += WALL_STEP
	return radius


## Lifts [pos] to at least [clearance] above the flat ground (y = 0).
static func clamp_above_ground(pos: Vector3, clearance: float) -> Vector3:
	pos.y = maxf(pos.y, clearance)
	return pos


## Point on the sphere around a center: yaw around the y axis, pitch above the plane.
static func orbit_position(
	center: Vector3,
	yaw_angle: float,
	pitch_angle: float,
	radius: float,
) -> Vector3:
	return (
		center
		+ (
			Vector3(
				sin(yaw_angle) * cos(pitch_angle),
				sin(pitch_angle),
				cos(yaw_angle) * cos(pitch_angle),
			)
			* radius
		)
	)
