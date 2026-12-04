class_name DebugCamera
extends Camera3D
## Freie Orbit-Kamera wie im Mockup: sie kreist langsam von selbst,
## Maus ziehen dreht, Mausrad zoomt, WASD verschiebt das Ziel,
## Gamepad-Sticks ebenso. Alle Werte werden gedämpft.

const START_TARGET := Vector3(0.0, 3.0, 0.0)
const START_YAW: float = 0.679
const START_PITCH: float = 0.688
const START_DISTANCE: float = 86.6
const MIN_PITCH: float = 0.094
const MAX_PITCH: float = 1.45
const MIN_DISTANCE: float = 6.0
const MAX_DISTANCE: float = 380.0
## Langsame Auto-Rotation in rad/s, sobald keine Eingabe mehr kommt.
const AUTO_ROTATE_SPEED: float = 0.037
## Sekunden ohne Eingabe, bis die Kamera von selbst kreist.
const IDLE_DELAY: float = 3.0
const MOUSE_SENSITIVITY: float = 0.006
const ORBIT_SPEED: float = 1.6
## Panen in Einheiten pro Sekundenbruchteil; mal dem Abstand, damit es mit dem
## Zoom skaliert.
const PAN_SPEED: float = 0.6
const ZOOM_STEP: float = 1.12
const ZOOM_SPEED: float = 1.5
## Faktor fürs Panen, solange die Leertaste gehalten wird.
const BOOST: float = 4.0
## Trackpad: Zoom je Einheit Wischweg bzw. Pinch.
const PAN_GESTURE_ZOOM: float = 0.08
const DAMPING: float = 8.0
const NEAR_PLANE: float = 0.5
## Mindestabstand der Kamera über dem Boden (y = 0).
const MIN_GROUND_CLEARANCE: float = 2.0
## Schrittweite (m) der Wandsuche zwischen Ziel und Kamera.
const WALL_STEP: float = 1.5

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
## Gebäude, vor die die Kamera rückt, statt in sie hineinzusehen; null = keine.
var walls: FootprintGrid = null


## Kamera einschalten, die Grafik-Optionen anwenden und die Pose herstellen.
func _ready() -> void:
	near = NEAR_PLANE
	current = true
	Settings.changed.connect(_on_settings_changed)
	apply_settings()
	_update_transform()


## Sichtfeld und ferne Clipping-Ebene aus den Grafik-Optionen übernehmen.
func apply_settings() -> void:
	fov = float(Settings.data.graphics.fov)
	far = ViewRanges.camera_far(Settings.data.graphics.view_distance)


## Nur die Grafik-Sektion betrifft die Kamera.
func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		apply_settings()


## Maustaste links zieht, das Rad zoomt; jede Eingabe hält die Kamera fest.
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


## Trackpad-Gesten (macOS liefert Zwei-Finger-Wischen statt Radklicks).
func _zoom_gesture(event: InputEvent) -> void:
	var pan: InputEventPanGesture = event as InputEventPanGesture
	if pan != null:
		distance *= exp(pan.delta.y * PAN_GESTURE_ZOOM)
		_idle = 0.0
	var mag: InputEventMagnifyGesture = event as InputEventMagnifyGesture
	if mag != null and mag.factor > 0.0:
		distance /= mag.factor
		_idle = 0.0


## Eingaben lesen, Auto-Rotation laufen lassen und gedämpft umsetzen.
func _process(delta: float) -> void:
	_read_actions(delta)
	if _idle >= IDLE_DELAY:
		yaw += AUTO_ROTATE_SPEED * delta
	_idle += delta
	_clamp()
	var t: float = 1.0 - exp(-DAMPING * delta)
	_cur_target = _cur_target.lerp(target, t)
	_cur_yaw = lerpf(_cur_yaw, yaw, t)
	_cur_pitch = lerpf(_cur_pitch, pitch, t)
	_cur_distance = lerpf(_cur_distance, distance, t)
	_update_transform()


## Tastatur-, Rad- und Gamepad-Achsen auf Ziel, Winkel und Abstand wenden.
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


## Neigung und Abstand auf die vorgegebenen Grenzen bringen.
func _clamp() -> void:
	pitch = clampf(pitch, MIN_PITCH, MAX_PITCH)
	distance = clampf(distance, MIN_DISTANCE, MAX_DISTANCE)


## Kamera auf die berechnete Orbit-Position setzen und auf das Ziel schauen.
func _update_transform() -> void:
	global_position = _camera_position()
	look_at(_cur_target, Vector3.UP)


## Die Orbit-Position, mindestens MIN_GROUND_CLEARANCE über dem Boden.
func _camera_position() -> Vector3:
	var reach := free_distance(walls, _cur_target, _cur_yaw, _cur_pitch, _cur_distance)
	var pos := orbit_position(_cur_target, _cur_yaw, _cur_pitch, reach)
	return clamp_above_ground(pos, MIN_GROUND_CLEARANCE)


## Abstand bis kurz vor dem ersten Gebäude auf dem Weg vom Ziel zur Kamera
## (wie ein Federarm), höchstens [param radius].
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


## Hebt [pos] auf mindestens [clearance] über den flachen Boden (y = 0).
static func clamp_above_ground(pos: Vector3, clearance: float) -> Vector3:
	pos.y = maxf(pos.y, clearance)
	return pos


## Punkt auf der Kugel um ein Zentrum: yaw um die y-Achse, pitch über der Ebene.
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
