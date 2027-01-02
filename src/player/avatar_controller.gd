class_name AvatarController
extends Node3D
## Player figure on foot: the [Avatar] from the own profile, camera in third or first person.
##
## WASD or left stick walk relative to the camera, the figure turns into the walking direction
## (in first person it always faces the view); mouse or right stick rotate the camera, Shift
## runs, G / View button switch the perspective. Solid things ([member solids]) stop it.

## First or third person switched (key G / View button, or the wheel at the ends).
signal perspective_changed(first_person: bool)

## Walking and running speed in m/s.
const WALK_SPEED: float = 1.8
const RUN_SPEED: float = 5.0
## How quickly the figure turns into the walking direction (per second).
const TURN_RATE: float = 10.0
## Body radius for collision in m.
const RADIUS: float = 0.4
## Camera: rad per mouse pixel and rad/s at full stick (sensitivity 1).
const MOUSE_SPEED: float = 0.0035
const STICK_SPEED: float = 2.8

## Facing of the figure around y; 0 means facing +z.
var _view := ViewHint.new()
var yaw: float = 0.0
## Obstacles: the city's building lots.
var lots: Array[Rect2] = []
## Real building footprints; when set they replace [member lots] while walking.
var walls: FootprintGrid = null
## Everything solid outdoors ([SolidWorld]); null: only [member walls] and cars.
var solids: SolidWorld = null
## Standing cars near a point as Vector3(x, z, yaw): `func(at: Vector2) -> Array[Vector3]`.
var standing: Callable = Callable()
## AI traffic the figure bumps into; null without a city.
var cars: VehicleTraffic = null
## The follow camera (doesn't rotate with the figure).
var camera: OrbitCamera
var body: Avatar
## Interiors: `func(from: Vector3, to: Vector3) -> Variant`; a Vector3 replaces
## the lot collision (walls, floor height), null means outdoors.
var blocker: Callable = Callable()
## Outdoor ground height (x, z) -> y; empty: flat at 0.
var ground: Callable = Callable()
## Interiors: `func(pivot: Vector3, at: Vector3) -> Vector3`, moves the camera in front of walls.
var camera_clip: Callable = Callable()
## Profile the figure is built from.
var _profile: Dictionary = {}
## The jump (Space / pad A), an offset of the visible body above the ground.
var jump := AvatarJump.new()
## Body and camera follow steps of a stair smoothly.
var stairs := StairEase.new()
## Wading, swimming and diving ([AvatarSwim]); keys {"down", "up", "jump"} of this frame.
var swim := AvatarSwim.new(jump)
var swim_keys := {}
var pose := SwimMotion.new()
var last_position := Vector3.ZERO


## Creates figure and camera; [param profile] like [member ClientState.avatar].
func setup(p_lots: Array[Rect2], profile: Dictionary = {}) -> void:
	lots = p_lots
	body = Avatar.new()
	body.add_to_group(CarLight.FIGURES)
	add_child(body)
	show_profile(profile)
	camera = OrbitCamera.new()
	camera.top_level = true
	add_child(camera)
	UnderwaterHaze.attach(camera, body)
	add_child(MouseCapture.new())


## Dresses the figure according to [param profile]; nothing happens without a change.
func show_profile(profile: Dictionary) -> void:
	if body == null or (body.config != null and profile == _profile):
		return
	_profile = profile.duplicate(true)
	body.apply(AvatarProfile.config(profile))


## Puts the figure at [param pos] (xz) facing [param p_yaw], near [param near_y], camera behind it.
func place(pos: Vector2, p_yaw: float, near_y: float = NAN) -> void:
	yaw = p_yaw
	var at := Vector3(pos.x, position.y if is_nan(near_y) else near_y, pos.y)
	if solids != null and not _indoors(at):
		var near := _ground_y(pos, at.y)
		var free := solids.free_spot(pos, near, CarReach.boxes_near(cars, standing, pos))
		at = Vector3(free.x, near, free.y)
	position = _move(at, at)  # no wall check along the way
	position.y = swim.arrive(position, NAN if _indoors(at) else near_y)
	stairs.reset()
	stairs.show_on(body, jump.height)
	rotation = Vector3(0.0, yaw, 0.0)
	if camera != null:
		AvatarWaterFrame._camera(self, 0.0)
		camera.reset_behind(yaw)
		_follow(0.0)


## Facing as a vector in the xz plane.
func forward() -> Vector2:
	return Vector2(sin(yaw), cos(yaw))


## Desired walk in the xz plane from [param input] (x right, y forward), relative to the camera.
static func wish_direction(input: Vector2, camera_yaw: float) -> Vector2:
	var ahead := Vector2(sin(camera_yaw), cos(camera_yaw))
	var right := Vector2(-ahead.y, ahead.x)
	return (right * input.x + ahead * input.y).limit_length(1.0)


func _physics_process(delta: float) -> void:
	# In menus stick and keys belong to the menu.
	var input := Vector2.ZERO
	if MouseCapture.blocked(get_tree()):
		GyroLook.rest()
	else:
		_look_with_stick(delta)
		input = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
		if Input.is_action_just_pressed("jump"):
			try_jump()
	swim_keys = AvatarWaterFrame.keys(MouseCapture.blocked(get_tree()))
	var dir := wish_direction(input, camera.yaw)
	last_position = position
	step(delta, dir, Input.is_action_pressed("avatar_run"))
	_air(delta)
	AvatarWaterFrame.run(self, delta, dir, position.distance_to(last_position))
	_follow(delta)


## Jumps if the figure stands on the ground (not sitting, not in the air); true if it did.
func try_jump() -> bool:
	var sitting := body != null and body.motion.is_sitting()
	if not jump.start(not sitting and swim.can_jump()):
		return false
	if body != null:
		body.motion.jump()
	return true


func _air(delta: float) -> void:
	var landed := jump.step(delta)
	if body == null or (jump.grounded() and not landed):
		return
	body.position.y = jump.height + stairs.offset
	if landed:
		body.motion.land()


## The mouse rotates the captured camera, the wheel changes the distance; zoomed all the way
## in it goes into first person and out again. The view key switches directly.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_view") or _is_view_key(event):
		get_viewport().set_input_as_handled()
		set_first_person(not camera.first_person)
		return
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look_by(motion.screen_relative * MOUSE_SPEED)
	var wheel := event as InputEventMouseButton
	if wheel != null and wheel.pressed:
		if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
			_view.zoom(self, -1.0, Time.get_ticks_msec())
		elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_view.zoom(self, 1.0, Time.get_ticks_msec())
	var mag := event as InputEventMagnifyGesture
	if mag != null and mag.factor > 0.01:
		_view.zoom(self, (1.0 - mag.factor) * 8.0, Time.get_ticks_msec())
	var pg := event as InputEventPanGesture
	if pg != null and absf(pg.delta.y) > 0.01:
		_view.zoom(self, pg.delta.y * 0.6, Time.get_ticks_msec())


## The view key (V) also switches on foot; on the pad its button runs, so keys only.
static func _is_view_key(event: InputEvent) -> bool:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return false
	return (
		k.is_action_pressed("car_view")
		or (k.physical_keycode == KEY_V and not k.ctrl_pressed and not k.meta_pressed)
	)


## Switches the camera between first and third person.
func set_first_person(on: bool) -> void:
	if camera == null or camera.first_person == on:
		return
	camera.set_first_person(on)
	if on:
		yaw = camera.yaw
	_follow(0.0)
	perspective_changed.emit(on)


## Rotates the camera by [param amount] (rad; positive y = mouse/stick down) with the mouse
## settings, or with [param pad] those of the right stick.
func look_by(amount: Vector2, pad := false) -> void:
	var controls: ControlsSettings = Settings.data.controls
	var speed := controls.pad_look_sensitivity if pad else controls.look_sensitivity
	_turn(amount * speed, controls.pad_invert_y if pad else controls.invert_y)


func _turn(amount: Vector2, invert: bool) -> void:
	camera.look(amount.x, amount.y if invert else -amount.y)


## One movement step in direction [param dir] (length 0..1 = fraction of the speed).
func step(delta: float, dir: Vector2, run: bool) -> void:
	if camera != null and camera.first_person:
		yaw = camera.yaw
	elif dir.length() > 0.01:
		yaw = lerp_angle(yaw, atan2(dir.x, dir.y), 1.0 - exp(-TURN_RATE * delta))
	var speed := swim.speed(RUN_SPEED if run else WALK_SPEED, run)
	var before := position
	var to := _not_rammed(before, before + swim.fall.way(delta, dir * speed * delta), delta)
	position = swim.resolve(before, to, dir, swim_keys, delta)
	var way := position - before
	stairs.step(way, delta, swim.in_water())
	stairs.show_on(body, jump.height)
	rotation = Vector3(0.0, yaw, 0.0)
	if body != null:  # against a wall it stands still; the height of a step is no walking speed
		body.motion.move(Vector2(way.x, way.z).length() / delta if delta > 0.0 else 0.0)


## A car pushes nobody along faster than they run: the server would refuse it ([MovementCheck]).
func _not_rammed(from: Vector3, wish: Vector3, delta: float) -> Vector3:
	var to := _move(from, wish)
	var most := maxf(from.distance_to(wish), RUN_SPEED * delta)
	var way := Vector2(to.x - from.x, to.z - from.z)
	if way.length() <= most or _indoors(from):
		return to
	var at := Vector2(from.x, from.z) + way.limit_length(most)
	return Vector3(at.x, _ground_y(at, to.y), at.y)


func _look_with_stick(delta: float) -> void:
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick != Vector2.ZERO:
		look_by(stick * STICK_SPEED * delta, true)
	var tilt := GyroLook.read(delta)
	if tilt != Vector2.ZERO:
		_turn(tilt, Settings.data.controls.pad_invert_y)


func _follow(delta: float) -> void:
	var pivot := position + Vector3(0.0, OrbitCamera.PIVOT_HEIGHT + stairs.offset, 0.0)
	camera.walls = walls
	camera.follow(pivot, lots, delta, AvatarWaterFrame.camera_clip(self))
	if body != null and camera.is_inside_tree():
		body.visible = not camera.first_person
		CameraSqueeze.fade(body, camera.crowds_figure(pivot))


## Indoors [member blocker] decides the position, outdoors the lots.
func _move(from: Vector3, to: Vector3) -> Vector3:
	if blocker.is_valid():
		var inside: Variant = blocker.call(from, to)
		if inside != null:
			return inside as Vector3
	return _collide(from, to)


func _indoors(at: Vector3) -> bool:
	return blocker.is_valid() and blocker.call(at, at) != null


## Walks to [param p] as far as solid things and cars allow and stays on the ground.
func _collide(from: Vector3, p: Vector3) -> Vector3:
	var q := Vector2(p.x, p.z)
	var boxes := CarReach.boxes_near(cars, standing, q)
	if solids != null:
		q = solids.walk(Vector2(from.x, from.z), q, from.y, boxes)
		return Vector3(q.x, _ground_y(q, p.y), q.y)
	for box: Vector3 in boxes:
		q += CarBoxHit.push_circle(q, RADIUS, box)
	if walls != null:
		q = walls.push_out(q, RADIUS)
		return Vector3(q.x, _ground_y(q, p.y), q.y)
	for r: Rect2 in lots:
		var grown: Rect2 = r.grow(RADIUS)
		if not grown.has_point(q):
			continue
		var dl: float = q.x - grown.position.x
		var dr: float = grown.end.x - q.x
		var dt: float = q.y - grown.position.y
		var db: float = grown.end.y - q.y
		var best: float = minf(minf(dl, dr), minf(dt, db))
		if best == dl:
			q.x = grown.position.x
		elif best == dr:
			q.x = grown.end.x
		elif best == dt:
			q.y = grown.position.y
		else:
			q.y = grown.end.y
	return Vector3(q.x, _ground_y(q, p.y), q.y)


func _ground_y(q: Vector2, near: float) -> float:
	return float(ground.call(q.x, q.y, near)) if ground.is_valid() else 0.0
