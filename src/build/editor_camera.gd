class_name EditorCamera
extends Camera3D
## Oblique top view (basis of [BuildCamera]): WASD/arrows or middle mouse button
## pan, mouse wheel zooms, Q/E turn the view smoothly by 45°. Zooming glides; the ground point
## under the mouse stays under it on every frame of the glide, the view tilts steeper the
## higher it gets, and the target stays over the map ([member bounds]).
## With a [member ground] the camera orbits the terrain point under the target (height
## counts from there) and never dips below the terrain; [method ground_point] hits the terrain.

const MIN_HEIGHT := 25.0
const MAX_HEIGHT := 900.0
## View angle near the ground and at full height (degrees, down is negative).
const PITCH_LOW := -52.0
const PITCH_HIGH := -72.0
const PAN_SPEED := 1.2
## Height factor per mouse wheel notch.
const ZOOM_STEP := 1.18
## How far (m) the target may leave [member bounds].
const BOUNDS_MARGIN := 120.0

var target := Vector2.ZERO
var height := 220.0
var yaw := 0.0
## Angle that [member yaw] glides toward (Q/E, gamepad).
var yaw_goal := 0.0
## Highest zoom (m); the editor sets it from the map size.
var max_height := MAX_HEIGHT
## Map area the target stays over (empty = no limit).
var bounds := Rect2()

const TURN_RATE := 9.0
const ZOOM_RATE := 11.0
const SHIFT_BOOST := 2.0
## How quickly the orbit height follows the terrain under the target (per second).
const GROUND_RATE := 6.0
## Minimum distance of the camera above the terrain in m.
const CLEARANCE := 10.0

## Terrain (null = flat ground at height 0).
var ground: GroundHeight = null

var _vis_height := 220.0
## Terrain height under the target (smoothed), base of the orbit.
var _base := 0.0
## Zoom to the mouse: {screen, ground}; the ground point is held under the screen point
## while the height glides. null = no zoom running or the view was moved since.
var _anchor: Variant = null


func _ready() -> void:
	far = 4000.0
	fov = 50.0
	_vis_height = height
	_apply()


func _process(delta: float) -> void:
	var dirty := false
	if not is_equal_approx(yaw, yaw_goal):
		yaw = lerpf(yaw, yaw_goal, 1.0 - exp(-TURN_RATE * delta))
		if absf(yaw - yaw_goal) < 0.05:
			yaw = yaw_goal
		dirty = true
	if not is_equal_approx(_vis_height, height):
		# Glide in log space: every notch feels the same, high up as close to the ground.
		var k := 1.0 - exp(-ZOOM_RATE * delta)
		_vis_height = exp(lerpf(log(_vis_height), log(height), k))
		if absf(_vis_height - height) < 0.05:
			_vis_height = height
		_hold_anchor()
		dirty = true
	if ground != null:
		var goal := ground.height_at(target.x, target.y)
		if absf(goal - _base) > 0.01:
			_base = lerpf(_base, goal, 1.0 - exp(-GROUND_RATE * delta))
			dirty = true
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
		var boost := SHIFT_BOOST if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
		target += view_dir(move.normalized()) * height * PAN_SPEED * boost * delta
		_anchor = null
		dirty = true
	if dirty:
		_apply()


func _unhandled_input(event: InputEvent) -> void:
	handle_input(event)


## Handles input (public so the build mode can feed it in from outside).
func handle_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed:
		var notches := mb.factor if mb.factor > 0.0 else 1.0
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_to_cursor(mb.position, pow(1.0 / ZOOM_STEP, notches))
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_to_cursor(mb.position, pow(ZOOM_STEP, notches))
	var mag := event as InputEventMagnifyGesture
	if mag != null and mag.factor > 0.01:
		_zoom_to_cursor(mag.position, 1.0 / mag.factor)
	var pg := event as InputEventPanGesture
	if pg != null and absf(pg.delta.y) > 0.01:
		_zoom_to_cursor(pg.position, pow(ZOOM_STEP, pg.delta.y * 0.5))
	var mm := event as InputEventMouseMotion
	if mm != null and mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		var scale := height / 400.0
		target -= view_dir(mm.relative) * scale
		_anchor = null
		_apply()
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_Q:
			turn(-45.0)
		elif key.physical_keycode == KEY_E:
			turn(45.0)


## Zooms toward the world point under [screen] (like Cities: Skylines / Blender): only the
## goal height changes here; [method _hold_anchor] keeps the point under the mouse while the
## height glides there.
func _zoom_to_cursor(screen: Vector2, factor: float) -> void:
	var next_h := clampf(height * factor, MIN_HEIGHT, max_height)
	if is_equal_approx(next_h, height):
		return
	height = next_h
	var under: Variant = ground_point(screen) if is_inside_tree() else null
	_anchor = null if under == null else {"screen": screen, "ground": under}


## Moves the target so the anchored ground point is under its screen point again.
func _hold_anchor() -> void:
	if _anchor == null:
		return
	var a: Dictionary = _anchor
	_apply()
	var now: Variant = ground_point(a["screen"] as Vector2)
	if now != null:
		target += (a["ground"] as Vector2) - (now as Vector2)
	if is_equal_approx(_vis_height, height):
		_anchor = null


## Starts a smooth turn by [delta] degrees (adds up when pressed repeatedly).
func turn(delta: float) -> void:
	yaw_goal += delta


## Screen direction [v] (x right, y down) as a ground direction for the current view.
func view_dir(v: Vector2) -> Vector2:
	return v.rotated(deg_to_rad(yaw))


## Sets the camera from target, height and view angle.
func _apply() -> void:
	if bounds.has_area():
		var lo := bounds.position - Vector2.ONE * BOUNDS_MARGIN
		target = target.clamp(lo, bounds.end + Vector2.ONE * BOUNDS_MARGIN)
	var h := _vis_height if _vis_height > 0.0 else height
	var pitch := pitch_at(h)
	rotation_degrees = Vector3(pitch, -yaw, 0.0)
	var back := h / tan(deg_to_rad(-pitch))
	var offset := view_dir(Vector2(0.0, back))
	var pos := Vector3(target.x + offset.x, _base + h, target.y + offset.y)
	if ground != null:
		var mid := (Vector2(pos.x, pos.z) + target) * 0.5
		var floor_y := maxf(
			ground.height_at(pos.x, pos.z), ground.height_at(mid.x, mid.y) + h * 0.25
		)
		pos.y = maxf(pos.y, floor_y + CLEARANCE)
	position = pos


## View angle at height [param h]: flatter near the ground, steeper high up (overview).
func pitch_at(h: float) -> float:
	var t := clampf((h - MIN_HEIGHT) / maxf(max_height - MIN_HEIGHT, 1.0), 0.0, 1.0)
	return lerpf(PITCH_LOW, PITCH_HIGH, smoothstep(0.0, 1.0, t))


## Sets the orbit base to the terrain under the target right away (jumps).
func snap_ground() -> void:
	_base = ground.height_at(target.x, target.y) if ground != null else 0.0


## Intersection of the mouse ray with the ground (terrain, else y = 0); null if there is none.
## [screen]: viewport position as `event.position` provides it.
func ground_point(screen: Vector2) -> Variant:
	var from := project_ray_origin(screen)
	var dir := project_ray_normal(screen)
	if ground != null:
		var on: Variant = TerrainRay.hit(ground, from, dir, far)
		if on != null:
			return on
	if absf(dir.y) < 0.0001:
		return null
	var t := -from.y / dir.y
	if t < 0.0:
		return null
	var hit := from + dir * t
	return Vector2(hit.x, hit.z)
