class_name HomeEditorCamera
extends Camera3D
## Room camera of the furnishing editor: Q/E turn smoothly by 90°, right-drag turns and
## tilts (25°–80°), T switches to the top view, the wheel zooms smoothly towards the pointer,
## WASD or middle-drag pan inside the room, F glides to the selection. Walls towards the
## camera are cut down automatically ([HomeWallCut]); V steps through Auto, 100, 50, 10 %.

const MIN_DIST := 2.6
const BASE_MAX_DIST := 28.0
const PITCH_MIN := 25.0
const PITCH_MAX := 80.0
const PITCH_TOP := 89.0
const PITCH_START := 48.0
const PAN_SPEED := 5.5
const ORBIT_SENS := 0.35
const TILT_SENS := 0.25
const RATE := 10.0
const WHEEL := 1.13
## Wall modes for V: -1 = automatic, else the height ratio.
const WALL_MODES: Array[float] = [-1.0, 1.0, 0.5, 0.1]
const WALL_NAMES: Array[String] = ["Automatisch", "100 %", "50 %", "10 %"]

var target := Vector3.ZERO
var dist := 8.5
var yaw := 45.0
var yaw_goal := 45.0
var pitch := PITCH_START
var top_view := false
## Lower limits of the photo mode ([HomePhoto]).
var min_dist := MIN_DIST
var pitch_min := PITCH_MIN
var wall_mode := 0
var _target_goal := Vector3.ZERO
var _pitch_goal := PITCH_START
var _pitch_before_top := PITCH_START
var _vis_dist := 8.5
var _base_dist := 8.5
var _max_dist := BASE_MAX_DIST
var _bounds := Vector2(5.0, 7.0)
var _origin := Vector3.ZERO
var _room: InteriorRoom
var _frame: Node3D
var _room_h := 2.6
var _cut_side := Vector2(INF, INF)


## [param frame]: node whose origin is the room centre (default the room itself).
func setup(
	room: InteriorRoom, room_size: Vector2, room_h: float = 2.6, frame: Node3D = null
) -> void:
	_room = room
	_frame = frame if frame != null else room
	_room_h = room_h
	HomeWallCut.cover_neon(room, true)
	_bounds = room_size * 0.5
	_origin = _frame.global_position
	target = _origin + Vector3(0.0, 0.5, 0.0)
	_target_goal = target
	_max_dist = maxf(BASE_MAX_DIST, room_size.length() * 2.2)
	_base_dist = clampf(room_size.length() * 1.05, 6.0, _max_dist * 0.6)
	dist = _base_dist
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


func reset_view() -> void:
	_target_goal = _origin + Vector3(0.0, 0.5, 0.0)
	dist = _base_dist
	yaw_goal = 45.0
	top_view = false
	_pitch_goal = PITCH_START


## Zoom in ([param delta] < 0) or out by wheel notches, towards [param screen] if given.
func zoom_step(delta: float, screen: Variant = null) -> void:
	var old := dist
	dist = clampf(dist * pow(WHEEL, delta), min_dist, _max_dist)
	if screen == null or is_equal_approx(old, dist):
		return
	var hit: Variant = plane_hit(screen as Vector2, _origin.y)
	if hit is Vector3:
		var h := hit as Vector3
		var k := dist / old
		_target_goal.x = h.x + (_target_goal.x - h.x) * k
		_target_goal.z = h.z + (_target_goal.z - h.z) * k
		_clamp_goal()


func toggle_top() -> void:
	top_view = not top_view
	if top_view:
		_pitch_before_top = _pitch_goal
		_pitch_goal = PITCH_TOP
		yaw_goal = roundf(yaw_goal / 90.0) * 90.0
	else:
		_pitch_goal = _pitch_before_top


## Glides to the local point [param local] of the room.
func focus_on(local: Vector3) -> void:
	_target_goal = _frame.to_global(local) if _frame != null else local
	dist = clampf(minf(dist, _base_dist * 0.7), min_dist, _max_dist)
	_clamp_goal()


## Next wall mode (V); returns its name.
func cycle_walls() -> String:
	wall_mode = (wall_mode + 1) % WALL_MODES.size()
	refresh_cut()
	return WALL_NAMES[wall_mode]


## Height ratio the walls show (1 in the automatic mode).
func wall_ratio() -> float:
	var m := WALL_MODES[wall_mode]
	return 1.0 if m < 0.0 else m


## Visible wall height for picking interior walls.
func wall_height(room_h: float) -> float:
	return room_h * wall_ratio()


## Height of the wall of area [param key] at local point [param p] that is still visible.
func wall_top(p: Vector3, key: String) -> float:
	var own := key.begins_with("wand:w") and WALL_MODES[wall_mode] < 0.0
	var side := _near_side()
	if own and maxf(side.x * p.x, side.y * p.z) > HomeWallCut.INNER_REACH:
		return HomeWallCut.LOW
	return wall_height(_room_h)


## Applies the wall cut again (after the room got new materials).
func refresh_cut() -> void:
	_cut_side = Vector2(INF, INF)
	_update_cut()


func _update_cut() -> void:
	if _room == null:
		return
	var auto := WALL_MODES[wall_mode] < 0.0
	var side := _near_side() if auto else Vector2.ZERO
	if side == _cut_side:
		return
	_cut_side = side
	HomeFurnishing.apply_wall_cut(_room, wall_ratio(), _room_h)
	HomeWallCut.apply(_room, side, _bounds, auto, _frame)


## Sides of the room towards the camera: -1, 0 or +1 per axis (room-local x and z).
func _near_side() -> Vector2:
	if top_view:
		return Vector2.ZERO
	var off := Vector2(0.0, 1.0).rotated(deg_to_rad(yaw))
	var local := _room.global_basis.inverse() * Vector3(off.x, 0.0, off.y)
	var s := Vector2.ZERO
	if absf(local.x) > 0.3:
		s.x = signf(local.x)
	if absf(local.z) > 0.3:
		s.y = signf(local.z)
	return s


func _process(delta: float) -> void:
	var k := 1.0 - exp(-RATE * delta)
	yaw = _ease(yaw, yaw_goal, k, 0.05)
	pitch = _ease(pitch, _pitch_goal, k, 0.05)
	_vis_dist = _ease(_vis_dist, dist, k, 0.01)
	target = target.lerp(_target_goal, k)
	if target.distance_to(_target_goal) < 0.002:
		target = _target_goal
	_pan_keys(delta)
	_apply()
	_update_cut()


static func _ease(v: float, goal: float, k: float, snap: float) -> float:
	var n := lerpf(v, goal, k)
	return goal if absf(n - goal) < snap else n


func _pan_keys(delta: float) -> void:
	if get_viewport() != null and get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var move := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A):
		move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) and not Input.is_key_pressed(KEY_CTRL):
		move.x += 1.0
	if Input.is_physical_key_pressed(KEY_W):
		move.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		move.y += 1.0
	if move != Vector2.ZERO:
		pan(move.normalized() * PAN_SPEED * delta)


## Moves the view by [param v] metres (x right, y towards the camera).
func pan(v: Vector2) -> void:
	var dir := v.rotated(deg_to_rad(yaw))
	_target_goal.x += dir.x
	_target_goal.z += dir.y
	_clamp_goal()


func handle_input(event: InputEvent) -> bool:
	var mag := event as InputEventMagnifyGesture
	if mag != null and mag.factor > 0.01:
		dist = clampf(dist / mag.factor, min_dist, _max_dist)
		return true
	var pg := event as InputEventPanGesture
	if pg != null and absf(pg.delta.y) > 0.01:
		zoom_step(pg.delta.y * 0.6, pg.position)
		return true
	var mm := event as InputEventMouseMotion
	if mm == null:
		return false
	if mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		yaw_goal += mm.relative.x * ORBIT_SENS
		yaw = yaw_goal
		if not top_view:
			_pitch_goal = clampf(_pitch_goal + mm.relative.y * TILT_SENS, pitch_min, PITCH_MAX)
			pitch = _pitch_goal
		return true
	if mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		pan(-mm.relative * (_vis_dist * 0.0025))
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


func _clamp_goal() -> void:
	_target_goal.x = clampf(_target_goal.x, _origin.x - _bounds.x, _origin.x + _bounds.x)
	_target_goal.z = clampf(_target_goal.z, _origin.z - _bounds.y, _origin.z + _bounds.y)


func _apply() -> void:
	var rad_p := deg_to_rad(pitch)
	var horiz := _vis_dist * cos(rad_p)
	var vert := _vis_dist * sin(rad_p)
	var off := Vector2(0.0, horiz).rotated(deg_to_rad(yaw))
	global_position = target + Vector3(off.x, vert, off.y)
	look_at(target, Vector3.UP)
