class_name PlayerModeSwitch
extends Node
## Switches between on foot ([AvatarController]) and car ([DriveController]).
## C/F: get in and out. G/View/V: perspective. In a taxi ([TaxiService]) the taxi decides exit.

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
enum Mode { FUSS = 1, AUTO = 2, TAXI = 3, BOOT = 4 }
enum Wish { NONE, CAR }

const ENTER_RADIUS: float = 2.4  # Max figure–car edge distance for getting in (m).
const NO_CAR := -1
const PARKED_CAR := -2
const OWN_CAR := -3
const LOCKED_CAR := -4
const EXIT_SIDE: float = 2.5  # Sideways exit distance from the car (m).

var mode: Mode = Mode.FUSS
var first_person: bool = false  # On foot; kept for the next figure.
var avatar: AvatarController = null
var phone: Dictionary = {}  # Own phone while app is open ([PhonePresence]); {} = put away.
var car_limit: float = CarPhysics.MAX_SPEED  # Top speed of the driven car (m/s).
var taxi_car: Node3D = null  # Taxi (TAXI) or boat (BOOT, [BoatController]).
var board: Callable = Callable()  # On foot without a car in reach, F asks this first.
var car_plan: Dictionary = {}  # Build plan of the own car ([TuningRules]).
var inside_view := false  # Inside view of cars and boats, apart from the one on foot.
var locked_near: Callable = Callable()  # Distance from a point to the nearest locked car.
var boat_near: Callable = Callable()  # Distance to a boat in reach: cars further off don't count.
var indoors := false  # Inside a building/apartment: cars outside are unreachable.
var _profile: Dictionary = {}  # Own, from the server ([method show_profile]).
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


## Takes over the server's profile; without a figure it is prebuilt once against stutter.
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
	if mode >= Mode.TAXI and taxi_car != null:
		return Vector2(taxi_car.position.x, taxi_car.position.z)
	return Vector2(_camera.target.x, _camera.target.z)


## Facing around y matching [method spot].
func heading() -> float:
	if mode == Mode.AUTO and _drive.car != null:
		return _drive.car.physics.yaw
	if mode == Mode.FUSS and avatar != null:
		return avatar.yaw
	if mode >= Mode.TAXI and taxi_car != null:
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


## Puts the player at [param pos] facing [param yaw] in mode [param wanted], never into a car.
func put(pos: Vector2, yaw: float, wanted: int) -> void:
	jumped.emit()
	if wanted == Mode.BOOT and mode == Mode.BOOT:
		taxi_car.call(&"place", pos, yaw)
		return
	if not PlayerModeRules.is_mode(wanted) or wanted >= Mode.TAXI:
		wanted = Mode.FUSS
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


## Keys C or F: in and out; on foot without a nearby vehicle F passes through to `interact`.
func _unhandled_input(event: InputEvent) -> void:
	var car_key := event.is_action_pressed("toggle_drive") or event.is_action_pressed("enter_car")
	if not car_key or mode >= Mode.TAXI:
		return
	var kind := near_car()
	var near := kind not in [NO_CAR, LOCKED_CAR]
	if mode == Mode.FUSS and kind == LOCKED_CAR:
		PlayerMood.locked(self)
		get_viewport().set_input_as_handled()
		return
	if mode == Mode.FUSS and not near and board.is_valid() and board.call():
		get_viewport().set_input_as_handled()
		return
	var target: Mode = next(mode, Wish.CAR, near)
	if target != mode:
		get_viewport().set_input_as_handled()
		_enter(target)


## Out of the car on foot while driving (the car sank or stands in deep water).
func leave_car() -> void:
	_enter(Mode.FUSS)


## Switches to the target mode.
func _enter(target: Mode) -> void:
	var from: Mode = mode
	var spot := Vector2(_camera.target.x, _camera.target.z)
	var yaw: float = _camera.yaw + PI
	var near_y := NAN
	if from == Mode.AUTO:
		spot = Vector2(_drive.car.position.x, _drive.car.position.z)
		near_y = _drive.car.position.y
		yaw = _drive.car.physics.yaw
		inside_view = _drive.inside_view
		mode = target
		var own := _drive.driving_own
		_drive.release(false)
		car_left.emit(own, spot, yaw)
	elif from == Mode.FUSS and avatar != null:
		spot = Vector2(avatar.position.x, avatar.position.z)
		near_y = avatar.position.y
		yaw = avatar.yaw
	match target:
		Mode.FUSS:
			var at := _drive.exit_spot(spot, yaw) if from == Mode.AUTO else spot
			_spawn_avatar(at, yaw, near_y)
		Mode.AUTO:
			_enter_car(from)
	_set_mode(from, target)


## On foot into the taxi or boat [param car]: the figure goes, its camera takes over.
func start_ride(car: Node3D, camera: Camera3D, as_mode := Mode.TAXI) -> void:
	_remove_avatar()
	taxi_car = car
	camera.make_current()
	mode = as_mode
	mode_changed.emit(mode)


## Out of the taxi or boat at [param pos] facing [param yaw], on foot, near [param near_y].
func end_ride(pos: Vector2, yaw: float, near_y: float = NAN) -> void:
	var y := taxi_car.position.y if is_nan(near_y) and is_instance_valid(taxi_car) else near_y
	taxi_car = null
	_spawn_avatar(pos, yaw, y)
	mode = Mode.FUSS
	mode_changed.emit(mode)


## Gets into the nearest car in reach (on foot).
func _enter_car(from: Mode) -> void:
	var i: int = near_car() if from == Mode.FUSS else NO_CAR
	if i in [NO_CAR, LOCKED_CAR]:
		return
	_remove_avatar()
	_drive.inside_view = inside_view
	if i == PARKED_CAR:
		_drive.resume()
	elif i == OWN_CAR:
		_drive.resume_own()
	else:
		_drive.start(_city.vehicles.vehicles[i])


## Puts the figure at [param pos] near [param near_y] and activates its camera.
func _spawn_avatar(pos: Vector2, yaw: float, near_y: float = NAN) -> void:
	avatar = AvatarController.new()
	avatar.name = "Avatar"
	avatar.setup(_city.lots, _profile)
	avatar.walls = _city.walls
	avatar.cars = _city.vehicles
	avatar.solids = _city.solids
	avatar.standing = _drive.standing_boxes
	avatar.ground = AvatarSwim.ground_at.bind(_city.road)
	avatar.swim.wire(avatar.ground, _city.road)
	_city.get_parent().add_child(avatar)
	avatar.camera.set_first_person(first_person)
	ViewHint.wire(avatar, self)
	avatar.place(pos, yaw, near_y)
	PlayerMood.wire(self)
	_camera.process_mode = Node.PROCESS_MODE_DISABLED
	avatar.camera.make_current()


## The editor takes over: out of the (parked) car, no figure, until [method put] places them anew.
func leave() -> void:
	if mode == Mode.AUTO and _drive.car != null:
		_drive.release(false)
	_remove_avatar()
	mode = Mode.FUSS
	mode_changed.emit(mode)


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
	var g: float = avatar.ground.call(avatar.position.x, avatar.position.z, avatar.position.y)
	var all := _city.vehicles.vehicles
	var reach := minf(ENTER_RADIUS, boat_near.call() if boat_near.is_valid() else INF)
	return CarReach.near_at(avatar.position, g, all, _drive, locked_near, reach, avatar.yaw)


## Takes over the target mode; a failed get-in (no car) stays in the starting mode.
func _set_mode(from: Mode, target: Mode) -> void:
	mode = target if target != Mode.AUTO or _drive.car != null else from
	if mode == Mode.AUTO and from != Mode.AUTO:
		car_entered.emit(_drive.driving_own)
	mode_changed.emit(mode)


func _on_driving_changed(active: bool) -> void:
	if active and mode == Mode.FUSS and avatar != null:
		_remove_avatar()
		mode = Mode.AUTO
		car_entered.emit(false)
		mode_changed.emit(mode)
