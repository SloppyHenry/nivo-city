class_name BoatController
extends Node
## The player and the boats: E takes the helm of a free boat in reach (the server decides), the
## car keys steer it, E gets out onto the bank or into the water. Physics in [BoatPhysics].

const NO_BOAT := -1
## The server's answer to a boarding is awaited this long (s).
const PATIENCE := 3.0
## Top speed the engine sound is tuned to (m/s).
const REVS := BoatPhysics.MAX_SPEED
## The road surfaces around the boat are read anew after this way (m), this far around it.
const DECK_STEP := 4.0
const DECK_AREA := 16.0

var client: GameClient
var modes: PlayerModeSwitch
var fleet: BoatFleet
var view := BoatCamera.new()
## Distance from a point to a taxi E would board (`func(at: Vector2) -> float`).
var taxi_near: Callable = Callable()
## Shows a refusal of the server.
var say: Callable = Callable()

var _city: CityLife
var _boat: BoatNode = null
var _figure: Avatar = null
var _sound: CarSound
var _horn := AudioStreamPlayer.new()
var _next: Callable
var _wait := 0.0
var _decks_at := Vector2.INF
## Railway tracks: not part of [RoadHeight], but a boat must fit under them too.
var _rails := PackedVector3Array()


func setup(
	p_client: GameClient, p_modes: PlayerModeSwitch, city: CityLife, p_fleet: BoatFleet
) -> void:
	client = p_client
	modes = p_modes
	fleet = p_fleet
	_city = city
	view.walls = city.walls
	view.road = city.road
	fleet.add_child(view.camera)  # in the 3D viewport, else it never becomes the current one
	_horn.stream = load(SoundPaths.HORN) as AudioStream
	_horn.bus = &"SFX"
	add_child(_horn)
	_next = modes.board
	modes.board = board
	modes.boat_near = distance
	modes.mode_changed.connect(_on_mode)
	Settings.changed.connect(func(_s: StringName) -> void: view.apply_settings())


## E would take the helm: a free boat is in reach and no car or taxi is closer (key hint).
func can_board() -> bool:
	return _reachable() != null and not modes.can_enter()


## Distance from the figure to the boat it reaches; INF without one.
func distance() -> float:
	var boat := _reachable()
	return INF if boat == null else BoatPhysics.distance(boat.pose(), modes.spot())


func _reachable() -> BoatNode:
	if modes.mode != PlayerModeSwitch.Mode.FUSS or modes.avatar == null or modes.indoors:
		return null
	var at := modes.spot()
	var boat := fleet.free_near(at, modes.avatar.position.y)
	if boat == null or not taxi_near.is_valid():
		return boat
	return null if float(taxi_near.call(at)) < BoatPhysics.distance(boat.pose(), at) else boat


## E on foot or swimming without a closer car; true = taken.
func board() -> bool:
	var boat := _reachable()
	if boat == null:
		return _next.is_valid() and bool(_next.call())
	if _wait <= 0.0:
		_wait = PATIENCE
		client.request(BoatMessage.board.bind(boat.nr))
	return true


## The server's list arrived: got the helm, or lost it.
func on_list(list: Array) -> void:
	fleet.own_id = client.state.player_id  # known only after the welcome
	fleet.show_list(list)
	var mine := fleet.mine()
	if _boat != null and mine != _boat:
		get_out()
	elif _boat == null and mine != null and _wait > 0.0:
		_take_helm(mine)


func refused(code: String, text: String) -> void:
	if code == BoatDesk.ERR_BOAT:
		_wait = 0.0
		if say.is_valid():
			say.call(text)


func _take_helm(boat: BoatNode) -> void:
	_wait = 0.0
	if modes.mode != PlayerModeSwitch.Mode.FUSS:
		return
	_boat = boat
	fleet.own = boat.nr
	_decks_at = Vector2.INF
	var inside := modes.inside_view
	view.start(boat, inside)
	modes.start_ride(boat, view.camera, PlayerModeSwitch.Mode.BOOT)
	_figure = Avatar.new()
	boat.add_child(_figure)
	_figure.apply(AvatarProfile.config(client.state.avatar))
	_figure.position = boat.helm(_figure)
	_figure.motion.set_sitting(true)
	_figure.visible = not inside
	_sound = CarSound.new()
	add_child(_sound)
	_sound.start(BoatNode.TYPE)


## Out at the nearest land in reach, else into the water beside the boat.
func get_out() -> void:
	if _boat == null:
		return
	var spot := _boat.physics.exit_spot(Vector2(AvatarController.RADIUS, AvatarController.RADIUS))
	var yaw := _boat.physics.yaw
	modes.inside_view = view.inside
	modes.end_ride(Vector2(spot.x, spot.y), yaw)


## However the ride ended: the boat lies still, driver and engine are gone.
func _on_mode(mode: PlayerModeSwitch.Mode) -> void:
	if _boat == null or mode == PlayerModeSwitch.Mode.BOOT:
		return
	fleet.own = NO_BOAT
	if is_instance_valid(_boat):
		_boat.driver = ""
		_boat.place(_boat.physics.position, _boat.physics.yaw)
	_boat = null
	if is_instance_valid(_figure):
		_figure.queue_free()
	_sound.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if _boat == null:
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			view.head.mouse(motion.screen_relative * AvatarController.MOUSE_SPEED, view.inside)
	elif event.is_action_pressed("toggle_drive") or event.is_action_pressed("enter_car"):
		get_viewport().set_input_as_handled()
		get_out()
	elif event.is_action_pressed("car_view") or event.is_action_pressed("toggle_view"):
		get_viewport().set_input_as_handled()
		view.set_inside(not view.inside)
		_figure.visible = not view.inside
	elif not view.inside and VehicleZoom.take(event, false, get_tree()):
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	if _boat == null:
		return
	var gas := Input.get_axis("car_back", "car_forward")
	var steer := Input.get_axis("car_left", "car_right")
	var turn := Input.get_axis("camera_orbit_right", "camera_orbit_left")
	view.head.stick(delta, view.inside)
	view.head.step(delta, turn, view.inside, _boat.physics.speed)
	steer_boat(delta, gas, steer, Input.is_action_pressed("car_brake"))
	if Input.is_action_just_pressed("car_horn"):
		_horn.play()


## One step with given controls (also for tests).
func steer_boat(delta: float, gas: float, steer: float, brake: bool) -> void:
	_read_decks()
	_boat.drive(delta, gas, steer, brake, fleet.around(_boat))
	_boat.show_pose(delta)
	view.step(delta)
	var p := _boat.physics
	_sound.drive(p.ahead, REVS, gas, brake)
	if p.knock > 0.0:
		PadRumble.car_step(p.knock, 0.0)


func _read_decks() -> void:
	var at := _boat.physics.position
	if _decks_at.distance_to(at) < DECK_STEP:
		return
	_decks_at = at
	if _rails.is_empty() and _city.get_parent() != null:
		_rails = BoatDecks.rails(_city.get_parent().get_node_or_null("Streets"))
	_boat.physics.set_decks(BoatDecks.near(_city.road, _rails, at, DECK_AREA))
