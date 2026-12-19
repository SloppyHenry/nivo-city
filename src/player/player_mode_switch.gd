class_name PlayerModeSwitch
extends Node
## Switches between bird view (free camera), on foot ([AvatarController]) and car
## ([DriveController]). G: bird view ↔ on foot, from the car back to bird view.
## C or E: get in and out. Esc in the car or on foot: back to bird view.
## In a taxi ([TaxiService]) the player only rides along; the taxi decides when to get out.

## The mode changed.
signal mode_changed(mode: Mode)
## Player position (xz, facing, mode), per physics step and after mode changes.
signal pose_changed(pos: Vector2, yaw: float, mode: Mode)
## Got into a car ([param own]: the own one, [OwnCar]) or out of one, left at [param at].
signal car_entered(own: bool)
signal car_left(own: bool, at: Vector2, yaw: float)

enum Mode { VOGEL, FUSS, AUTO, TAXI }
## Wish from a key.
enum Wish { NONE, WALK, CAR, BIRD }

## Largest figure–car distance for getting in, in m.
const ENTER_RADIUS: float = 6.0
## Return values of [method near_car] without an AI car index.
const NO_CAR := -1
const PARKED_CAR := -2
const OWN_CAR := -3
const LOCKED_CAR := -4
## Sideways distance of the figure to the car when getting out, in m.
const EXIT_SIDE: float = 2.5

var mode: Mode = Mode.VOGEL
## false in multiplayer: no switch to bird view (Esc stays with the pause menu).
var bird_allowed: bool = true
var avatar: AvatarController = null
## The own phone while the app is open ([PhonePresence]); {} = put away.
var phone: Dictionary = {}
## Top speed of the driven car (m/s), lower with an empty battery.
var car_limit: float = CarPhysics.MAX_SPEED
## The taxi the player rides in (mode TAXI).
var taxi_car: Node3D = null
## On foot without a car in reach, E asks this first; true = taken (a taxi to board).
var board: Callable = Callable()
## Build plan of the own car ([TuningRules]).
var car_plan: Dictionary = {}
## Distance from a point to the nearest locked car (parked city and other players' cars).
var locked_near: Callable = Callable()
## Own profile according to the server (see [method show_profile]).
var _profile: Dictionary = {}
var _camera: DebugCamera
var _city: CityLife
var _drive: DriveController


## Connects free camera, city life and car control.
func setup(camera: DebugCamera, city: CityLife, drive: DriveController) -> void:
	_camera = camera
	_city = city
	_drive = drive
	_drive.driving_changed.connect(_on_driving_changed)
	# Only at the end of the frame: after the switch the figure is often moved again (loading).
	mode_changed.connect(func(_mode: Mode) -> void: report_pose.call_deferred())


## Takes over the profile confirmed by the server. Without a figure it is prebuilt once
## so the first switch to on-foot doesn't stutter (the parts stay in memory).
func show_profile(profile: Dictionary) -> void:
	if profile == _profile:
		return
	_profile = profile.duplicate(true)
	if avatar != null:
		avatar.show_profile(_profile)
	else:
		var warm := Avatar.new()
		warm.apply(AvatarProfile.config(_profile))
		warm.free()


## Target mode from the current mode and the wish; [param car_near] = car in reach,
## [param bird] = bird view allowed.
static func next(current: Mode, wish: Wish, car_near: bool, bird: bool = true) -> Mode:
	var target := PlayerModeRules.target(current, wish, car_near)
	return current if target == Mode.VOGEL and not bird else target


## Index of the nearest point within [param radius] around [param at], otherwise −1.
static func nearest(points: Array[Vector2], at: Vector2, radius: float) -> int:
	return DriveController.pick_index(points, at, radius)


## The player's spot in the xz plane: car, figure or the free camera's look-at target.
func spot() -> Vector2:
	if mode == Mode.AUTO and _drive.car != null:
		return Vector2(_drive.car.position.x, _drive.car.position.z)
	if mode == Mode.FUSS and avatar != null:
		return Vector2(avatar.position.x, avatar.position.z)
	if mode == Mode.TAXI and taxi_car != null:
		return Vector2(taxi_car.position.x, taxi_car.position.z)
	return Vector2(_camera.target.x, _camera.target.z)


## Facing around y matching [method spot].
func heading() -> float:
	if mode == Mode.AUTO and _drive.car != null:
		return _drive.car.physics.yaw
	if mode == Mode.FUSS and avatar != null:
		return avatar.yaw
	if mode == Mode.TAXI and taxi_car != null:
		return taxi_car.rotation.y
	return _camera.yaw


## Reports the current position through [signal pose_changed].
func report_pose() -> void:
	if _camera != null:
		pose_changed.emit(spot(), heading(), mode)


func _physics_process(_delta: float) -> void:
	if _drive != null and _drive.car != null:
		_drive.car.physics.limit = car_limit if _drive.driving_own else CarPhysics.MAX_SPEED
		if _drive.driving_own and _drive.car.shown_plan != car_plan:
			_drive.car.apply_plan(car_plan)
	report_pose()
	_show_phone()


## In the hand on foot, in the dashboard holder while driving.
func _show_phone() -> void:
	if avatar != null and avatar.body != null:
		avatar.body.phone.show_phone(phone)
	if _drive == null:
		return
	if _drive.car != null:
		PhoneProp.mount(_drive.car, phone)
	if _drive.parked != null:
		PhoneProp.mount(_drive.parked, {})


## Puts the player at [param pos] facing [param yaw] in mode [param wanted]. Nobody is
## put into a car this way.
func put(pos: Vector2, yaw: float, wanted: Mode) -> void:
	if wanted == Mode.VOGEL and not bird_allowed:
		wanted = Mode.FUSS
	if _drive.car != null:
		_drive.car.place(pos, yaw)
	# Whoever walks appears at the free camera's look-at target.
	_camera.jump_to(Vector3(pos.x, 0.0, pos.y))
	if wanted != Mode.AUTO and mode != wanted:
		_enter(wanted)
	if mode == Mode.VOGEL and not bird_allowed:
		_enter(Mode.FUSS)
	if mode == Mode.FUSS and avatar != null:
		avatar.place(pos, yaw)
	if _city.citizens != null:
		_city.citizens.bumper = avatar


## Translates keys into wishes and switches the mode.
func _unhandled_input(event: InputEvent) -> void:
	var wish: Wish = _wish(event)
	if wish == Wish.NONE or mode == Mode.TAXI:
		return
	get_viewport().set_input_as_handled()
	var near := near_car() not in [NO_CAR, LOCKED_CAR]
	if mode == Mode.FUSS and wish == Wish.CAR and not near and board.is_valid() and board.call():
		return
	var target: Mode = next(mode, wish, near, bird_allowed)
	if target != mode:
		_enter(target)


## Wish from the event; Esc only counts outside the bird view, E only on foot/in the car.
func _wish(event: InputEvent) -> Wish:
	if event.is_action_pressed("toggle_walk"):
		return Wish.WALK
	if event.is_action_pressed("toggle_drive"):
		return Wish.CAR
	if mode != Mode.VOGEL and event.is_action_pressed("enter_car"):
		return Wish.CAR
	if bird_allowed and mode != Mode.VOGEL and event.is_action_pressed("ui_cancel"):
		return Wish.BIRD
	return Wish.NONE


## Switches to the target mode.
func _enter(target: Mode) -> void:
	var from: Mode = mode
	var spot := Vector2(_camera.target.x, _camera.target.z)
	var yaw: float = _camera.yaw + PI
	if from == Mode.AUTO:
		spot = Vector2(_drive.car.position.x, _drive.car.position.z)
		yaw = _drive.car.physics.yaw
		mode = target
		var own := _drive.driving_own
		_drive.release(target == Mode.VOGEL)
		car_left.emit(own, spot, yaw)
	elif from == Mode.FUSS:
		spot = Vector2(avatar.position.x, avatar.position.z)
		yaw = avatar.yaw
	match target:
		Mode.VOGEL:
			_remove_avatar()
			_camera.target = Vector3(spot.x, 0.0, spot.y)
			_camera.process_mode = Node.PROCESS_MODE_INHERIT
			_camera.make_current()
		Mode.FUSS:
			var side: float = EXIT_SIDE if from == Mode.AUTO else 0.0
			_spawn_avatar(spot + Vector2(cos(yaw), -sin(yaw)) * side, yaw)
		Mode.AUTO:
			_enter_car(from)
	_set_mode(from, target)


## On foot into the taxi [param car]: the figure goes, its camera takes over.
func start_ride(car: Node3D, camera: Camera3D) -> void:
	_remove_avatar()
	taxi_car = car
	camera.make_current()
	mode = Mode.TAXI
	mode_changed.emit(mode)


## Out of the taxi at [param pos] facing [param yaw], on foot.
func end_ride(pos: Vector2, yaw: float) -> void:
	taxi_car = null
	_spawn_avatar(pos, yaw)
	mode = Mode.FUSS
	mode_changed.emit(mode)


## Gets into a car: on foot the nearest one in reach, in bird view the one in the screen center.
func _enter_car(from: Mode) -> void:
	if from == Mode.FUSS:
		var i: int = near_car()
		_remove_avatar()
		if i == PARKED_CAR:
			_drive.resume()
		elif i == OWN_CAR:
			_drive.resume_own()
		else:
			_drive.start(_city.vehicles.vehicles[i])
	else:
		_drive.take_center()


## Puts the figure at [param pos] and activates its camera.
func _spawn_avatar(pos: Vector2, yaw: float) -> void:
	avatar = AvatarController.new()
	avatar.name = "Avatar"
	avatar.setup(_city.lots, _profile)
	avatar.walls = _city.walls
	avatar.cars = _city.vehicles
	avatar.ground = _ground_at
	_city.get_parent().add_child(avatar)
	avatar.place(pos, yaw)
	_camera.process_mode = Node.PROCESS_MODE_DISABLED
	avatar.camera.make_current()


## Street surface under the figure (bridges near [param near]), else the terrain.
func _ground_at(x: float, z: float, near: float) -> float:
	var h := _city.road.height_at(x, z, near)
	return _city.road.ground_at(x, z) if is_nan(h) else h


## Figur entfernen.
func _remove_avatar() -> void:
	if avatar != null:
		avatar.queue_free()
		avatar = null


## true while on foot with a car in reach (the action prompt shows "einsteigen").
func can_enter() -> bool:
	return mode == Mode.FUSS and near_car() not in [NO_CAR, LOCKED_CAR]


## Index of the nearest AI car within the figure's reach, or [constant PARKED_CAR],
## [constant OWN_CAR], [constant LOCKED_CAR], [constant NO_CAR] ([CarReach]).
func near_car() -> int:
	if avatar == null or _city.vehicles == null:
		return NO_CAR
	var at := Vector2(avatar.position.x, avatar.position.z)
	return CarReach.near(at, _city.vehicles.vehicles, _drive, locked_near, ENTER_RADIUS)


## Takes over the target mode; a failed get-in (no car) stays in the starting mode.
func _set_mode(from: Mode, target: Mode) -> void:
	mode = target if target != Mode.AUTO or _drive.car != null else from
	if mode == Mode.AUTO and from != Mode.AUTO:
		car_entered.emit(_drive.driving_own)
	mode_changed.emit(mode)


## Car takeover via mouse click in bird view.
func _on_driving_changed(active: bool) -> void:
	if active and mode == Mode.VOGEL:
		mode = Mode.AUTO
		car_entered.emit(false)
		mode_changed.emit(mode)
