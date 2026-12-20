class_name PlayerModeSwitch
extends Node
## Switches between on foot ([AvatarController]) and car ([DriveController]).
## C or E: get in and out. G / View button / V switch first ↔ third person (on foot and in the car).
## In a taxi ([TaxiService]) the player only rides along; the taxi decides when to get out.

## The mode changed.
signal mode_changed(mode: Mode)
## Player position (xz, facing, mode), per physics step and after mode changes.
signal pose_changed(pos: Vector2, yaw: float, mode: Mode)
## The player was put somewhere ([method put]): the next pose is a jump, not a walk.
signal jumped
## Got into a car ([param own]: the own one, [OwnCar]) or out of one, left at [param at].
signal car_entered(own: bool)
signal car_left(own: bool, at: Vector2, yaw: float)

## The numbers are in saves and messages; 0 was the removed bird view.
enum Mode { FUSS = 1, AUTO = 2, TAXI = 3 }
## Wish from a key.
enum Wish { NONE, CAR }

## Largest figure–car body-edge distance for getting in, in m.
const ENTER_RADIUS: float = 2.4
## Return values of [method near_car] without an AI car index.
const NO_CAR := -1
const PARKED_CAR := -2
const OWN_CAR := -3
const LOCKED_CAR := -4
## Sideways distance of the figure to the car when getting out, in m.
const EXIT_SIDE: float = 2.5

var mode: Mode = Mode.FUSS
## First person on foot; kept for the next figure.
var first_person: bool = false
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
var indoors := false  # Inside a building/apartment: cars outside are unreachable.
## Own profile according to the server (see [method show_profile]).
var _profile: Dictionary = {}
## Start and editor camera: only the spot until the first figure stands.
var _camera: DebugCamera
var _city: CityLife
var _drive: DriveController


## Connects start camera, city life and car control.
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


## Target mode from the current mode and the wish; [param car_near] = car in reach.
static func next(current: Mode, wish: Wish, car_near: bool) -> Mode:
	return PlayerModeRules.target(current, wish, car_near)


## Index of the nearest point within [param radius] around [param at], otherwise −1.
static func nearest(points: Array[Vector2], at: Vector2, radius: float) -> int:
	return DriveController.pick_index(points, at, radius)


## The player's spot in the xz plane: car, figure, taxi; before the first figure the start camera.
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
func put(pos: Vector2, yaw: float, wanted: int) -> void:
	if not PlayerModeRules.is_mode(wanted) or wanted == Mode.TAXI:
		wanted = Mode.FUSS
	jumped.emit()
	if _drive.car != null:
		_drive.car.place(pos, yaw)
	# A new figure appears at the start camera's look-at target.
	_camera.jump_to(Vector3(pos.x, 0.0, pos.y))
	if mode == Mode.FUSS and avatar == null and wanted != Mode.AUTO:
		_spawn_avatar(pos, yaw)
		_set_mode(mode, Mode.FUSS)
	elif wanted != Mode.AUTO and mode != wanted:
		_enter(wanted as Mode)
	if mode == Mode.FUSS and avatar != null:
		avatar.place(pos, yaw)
	if _city.citizens != null:
		_city.citizens.bumper = avatar


## Translates keys (C or E: in and out) into wishes and switches the mode.
func _unhandled_input(event: InputEvent) -> void:
	var car_key := event.is_action_pressed("toggle_drive") or event.is_action_pressed("enter_car")
	var wish: Wish = Wish.CAR if car_key else Wish.NONE
	if wish == Wish.NONE or mode == Mode.TAXI:
		return
	get_viewport().set_input_as_handled()
	var near := near_car() not in [NO_CAR, LOCKED_CAR]
	if mode == Mode.FUSS and wish == Wish.CAR and not near and board.is_valid() and board.call():
		return
	var target: Mode = next(mode, wish, near)
	if target != mode:
		_enter(target)


## Switches to the target mode.
func _enter(target: Mode) -> void:
	var from: Mode = mode
	var spot := Vector2(_camera.target.x, _camera.target.z)
	var yaw: float = _camera.yaw + PI
	if from == Mode.AUTO:
		spot = Vector2(_drive.car.position.x, _drive.car.position.z)
		yaw = _drive.car.physics.yaw
		first_person = _drive.inside_view
		mode = target
		var own := _drive.driving_own
		_drive.release(false)
		car_left.emit(own, spot, yaw)
	elif from == Mode.FUSS and avatar != null:
		spot = Vector2(avatar.position.x, avatar.position.z)
		yaw = avatar.yaw
	match target:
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


## Gets into the nearest car in reach (on foot).
func _enter_car(from: Mode) -> void:
	var i: int = near_car() if from == Mode.FUSS else NO_CAR
	if i in [NO_CAR, LOCKED_CAR]:
		return
	_remove_avatar()
	_drive.inside_view = first_person
	if i == PARKED_CAR:
		_drive.resume()
	elif i == OWN_CAR:
		_drive.resume_own()
	else:
		_drive.start(_city.vehicles.vehicles[i])


## Puts the figure at [param pos] and activates its camera.
func _spawn_avatar(pos: Vector2, yaw: float) -> void:
	avatar = AvatarController.new()
	avatar.name = "Avatar"
	avatar.setup(_city.lots, _profile)
	avatar.walls = _city.walls
	avatar.cars = _city.vehicles
	avatar.ground = _ground_at
	_city.get_parent().add_child(avatar)
	avatar.camera.set_first_person(first_person)
	avatar.perspective_changed.connect(func(on: bool) -> void: first_person = on)
	avatar.place(pos, yaw)
	_camera.process_mode = Node.PROCESS_MODE_DISABLED
	avatar.camera.make_current()


## Takes the player out of the world (the editor takes over): gets out of the car
## (it stays parked) and removes the figure. Afterwards [method put] places them anew.
func leave() -> void:
	if mode == Mode.AUTO and _drive.car != null:
		_drive.release(false)
	_remove_avatar()
	mode = Mode.FUSS
	mode_changed.emit(mode)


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


## Nearest reachable AI car index, or PARKED_CAR / OWN_CAR / LOCKED_CAR / NO_CAR ([CarReach]).
func near_car() -> int:
	if indoors or avatar == null or _city.vehicles == null:
		return NO_CAR
	var p := avatar.position
	var g := _ground_at(p.x, p.z, p.y) if _city.road != null else NAN
	var v := _city.vehicles.vehicles
	return CarReach.near_at(p, g, v, _drive, locked_near, ENTER_RADIUS, avatar.yaw)


## Takes over the target mode; a failed get-in (no car) stays in the starting mode.
func _set_mode(from: Mode, target: Mode) -> void:
	mode = target if target != Mode.AUTO or _drive.car != null else from
	if mode == Mode.AUTO and from != Mode.AUTO:
		car_entered.emit(_drive.driving_own)
	mode_changed.emit(mode)


## Car started from outside (editor start, tools): the figure goes, the mode follows.
func _on_driving_changed(active: bool) -> void:
	if active and mode == Mode.FUSS and avatar != null:
		_remove_avatar()
		mode = Mode.AUTO
		car_entered.emit(false)
		mode_changed.emit(mode)
