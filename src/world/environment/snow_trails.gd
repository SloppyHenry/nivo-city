class_name SnowTrails
extends Node
## Tracks in the snow, drawn on the GPU: a 2D SubViewport of [constant SIZE]²
## pixels ([constant METERS_PER_PX] m each) that is never cleared. Wheels and
## feet are stamped in as blocky pixels; while it snows a faint black veil
## goes over the whole map, so old tracks fill up again. The map is anchored
## in world space and repeats every SIZE * METERS_PER_PX m (no shifting);
## the shaders use it only within half that distance of the camera
## (global parameters snow_trail_map / snow_trail_rect, weather_snow.gdshaderinc).
## Cars join the group [constant CARS], walkers [constant FEET].

const CARS := &"snow_trail_cars"
const FEET := &"snow_trail_feet"
const SIZE := 1024
const METERS_PER_PX := 0.125
## Width of a wheel rut and radius of a footprint, in pixels.
const RUT_PX := 2.6
const FOOT_PX := 1.1
const UPDATE_S := 0.05
## Only actors this close to the camera draw (the map repeats every 128 m).
const REACH_M := 56.0
## Farther than this between two updates is a jump (respawn), not a drive.
const JUMP_M := 4.0
## Half track width of a car and distance of the feet from the body centre.
const HALF_TRACK := 0.8
const HALF_STEP := 0.13
const STEP_M := 0.65
## Strength per pass of a wheel and of a foot (0..1).
const WHEEL_PRESS := 0.2
const FOOT_PRESS := 0.3
## At full snowfall a track is filled up again after this many seconds.
const REFILL_S := 240.0
## Below this snow cover the map is cleared.
const CLEAR_COVER := 0.03

## Snow cover and snowfall 0..1, set by [WeatherView].
var cover := 0.0
var snowfall := 0.0
var _vp := SubViewport.new()
var _painter := _Painter.new()
var _last := {}
var _wait := 0.0
var _veil := 0.0
var _cam_at := Vector2.ZERO


class _Painter:
	extends Node2D
	# [Vector2 from, Vector2 to, float strength]; from == to: a footprint.
	var stamps: Array = []
	var veil := 0.0
	var wipe := false

	func _draw() -> void:
		var full := Rect2(Vector2.ZERO, Vector2(SIZE, SIZE))
		if wipe:
			draw_rect(full, Color.BLACK)
		elif veil > 0.0:
			draw_rect(full, Color(0.0, 0.0, 0.0, veil))
		for s: Array in stamps:
			var a: Vector2 = s[0]
			var b: Vector2 = s[1]
			# The map repeats: move the stroke into it as a whole.
			var off := Vector2(posmod(int(floor(a.x)), SIZE), posmod(int(floor(a.y)), SIZE))
			off -= a.floor()
			var col := Color(1.0, 1.0, 1.0, s[2])
			if a == b:
				draw_circle(a + off, FOOT_PX, col, true, -1.0, true)
			else:
				# Anti-aliased strokes: no pixel stairs on lines at an angle to the map.
				draw_line(a + off, b + off, col, RUT_PX, true)
		stamps.clear()
		veil = 0.0
		wipe = false


func _ready() -> void:
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.disable_3d = true
	_vp.transparent_bg = false
	_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(_vp)
	_vp.add_child(_painter)
	# The viewport starts with the grey default clear colour: wipe it black.
	_painter.wipe = true
	_painter.queue_redraw()
	RenderingServer.global_shader_parameter_set(&"snow_trail_map", _vp.get_texture())


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	var dt := UPDATE_S - _wait
	_wait = UPDATE_S
	if cover < CLEAR_COVER:
		if not _last.is_empty():
			_last.clear()
			_painter.wipe = true
			_painter.queue_redraw()
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null:
		_cam_at = Vector2(cam.global_position.x, cam.global_position.z)
		RenderingServer.global_shader_parameter_set(
			&"snow_trail_rect",
			Vector4(cam.global_position.x, cam.global_position.z, SIZE * METERS_PER_PX, 1.0)
		)
	# Refill: 8-bit blending needs steps of at least 2/255.
	_veil += snowfall * dt / REFILL_S
	if _veil >= 2.0 / 255.0:
		_painter.veil = _veil
		_veil = 0.0
	var seen := {}
	for n: Node in get_tree().get_nodes_in_group(CARS):
		_track_car(n as Node3D, seen)
	for n: Node in get_tree().get_nodes_in_group(FEET):
		_track_feet(n as Node3D, seen)
	for id: int in _last.keys():
		if not seen.has(id):
			_last.erase(id)
	_painter.queue_redraw()


## Map pixel of a world position (before wrapping).
static func pixel_of(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) / METERS_PER_PX


func _track_car(car: Node3D, seen: Dictionary) -> void:
	if car == null or not car.is_inside_tree():
		return
	var id := car.get_instance_id()
	var xf := car.global_transform
	if Vector2(xf.origin.x, xf.origin.z).distance_to(_cam_at) > REACH_M:
		return
	seen[id] = true
	var side := xf.basis.x.normalized() * HALF_TRACK
	var left := pixel_of(xf.origin - side)
	var right := pixel_of(xf.origin + side)
	var prev: Variant = _last.get(id)
	_last[id] = [left, right]
	if prev == null:
		return
	var pl: Vector2 = prev[0]
	var pr: Vector2 = prev[1]
	# Teleports and standing cars leave no line.
	if pl.distance_to(left) > JUMP_M / METERS_PER_PX or pl.distance_squared_to(left) < 0.25:
		return
	_line(pl, left, WHEEL_PRESS)
	_line(pr, right, WHEEL_PRESS)


func _track_feet(body: Node3D, seen: Dictionary) -> void:
	if body == null or not body.is_inside_tree():
		return
	var id := body.get_instance_id()
	var p := body.global_position
	if Vector2(p.x, p.z).distance_to(_cam_at) > REACH_M:
		return
	seen[id] = true
	var prev: Variant = _last.get(id)
	if prev == null:
		_last[id] = [p, 0]
		return
	var from: Vector3 = prev[0]
	var d := Vector2(p.x - from.x, p.z - from.z)
	if d.length() < STEP_M:
		return
	if d.length() > 6.0:
		_last[id] = [p, 0]
		return
	var foot: int = prev[1]
	var dir := d.normalized()
	var side := Vector2(-dir.y, dir.x) * (HALF_STEP if foot == 0 else -HALF_STEP)
	var at := pixel_of(p + Vector3(side.x, 0.0, side.y))
	_painter.stamps.append([at, at, FOOT_PRESS])
	_last[id] = [p, 1 - foot]


func _line(a: Vector2, b: Vector2, amount: float) -> void:
	_painter.stamps.append([a, b, amount])
