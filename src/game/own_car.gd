class_name OwnCar
extends Node
## The own car in the game (Roadmap phase 16): stands where the server says ([OwnCarDesk]),
## reports getting in and out, blinks when its owner comes close on foot (and when locked),
## and wires the parked city cars ([ParkedCars]) and the other players' cars
## ([RemoteParkedCars]): those are locked ("Abgeschlossen") and solid. Display and input only.

## Blink when the owner on foot comes closer than this (m); again after going beyond the second.
const FIND_RADIUS := 25.0
const FIND_RESET := 35.0
## Hazard lights: on/off rhythm (s), how long when found and when locked.
const BLINK_S := 0.5
const FIND_TIME := 3.0
const LOCK_TIME := 1.0
## Obstacles for the local AI traffic are refreshed this often (s).
const OBSTACLE_EVERY := 0.5

var client: GameClient
var modes: PlayerModeSwitch
var drive: DriveController
var city: ParkedCars
var others: RemoteParkedCars
var _life: CityLife
var _net: MobilNet
var _color := Color.WHITE
var _built := false
var _near := false
var _blink := 0.0
var _obstacle_wait := 0.0


## Puts the own car, the parked city cars and the other players' cars into [param world].
static func wire(world: Node, net: MobilNet, game_client: GameClient) -> void:
	var scene := world.get_node("PixelViewport/SubViewport/Scene3D") as Node3D
	var own := OwnCar.new()
	own.name = "OwnCar"
	own.client = game_client
	own.modes = world.get_node("PlayerModeSwitch") as PlayerModeSwitch
	own.drive = world.get_node("DriveController") as DriveController
	own._life = scene.get_node("CityLife") as CityLife
	own._net = net
	own.city = ParkedCars.new()
	own.city.name = "ParkedCars"
	own.city.road = own._life.road
	scene.add_child(own.city)
	own.others = RemoteParkedCars.new()
	own.others.name = "RemoteParkedCars"
	own.others.road = own._life.road
	scene.add_child(own.others)
	world.add_child(own)
	own._connect(world.get_node("Hud"))


func _connect(hud: Node) -> void:
	client.state_changed.connect(show_state)
	client.parked_received.connect(others.set_spot)
	client.car_received.connect(others.set_plan)
	client.players_changed.connect(others.keep_only)
	modes.car_entered.connect(_on_entered)
	modes.car_left.connect(_on_left)
	modes.locked_near = func(at: Vector2) -> float:
		return minf(city.nearest(at), others.nearest(at))
	drive.more_boxes = func(at: Vector2) -> Array[Vector3]:
		var out := city.boxes_near(at)
		out.append_array(others.boxes_near(at))
		return out
	var shut := ActionPrompt.new()
	shut.name = "LockedPrompt"
	shut.verb = "Abgeschlossen"
	shut.source = func() -> bool:
		return (
			modes.mode == PlayerModeSwitch.Mode.FUSS
			and modes.near_car() == PlayerModeSwitch.LOCKED_CAR
		)
	hud.add_child(shut)


## Takes over the server's snapshot: where the own car stands, its build; the city's parked
## cars appear with the first snapshot (they depend on the hour).
func show_state(state: ClientState) -> void:
	if not _built and _net != null:
		_built = true
		var hour := fmod(state.clock_seconds / 3600.0, 24.0)
		city.build(_net.parked_cars(hour, OwnCarRules.PARK_SEED))
	var spot := OwnCarRules.parked_spot(state.life)
	if spot.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = state.player_id.hash()
	_color = VehicleParts.random_color(rng)
	drive.park_own(_color, Vector2(float(spot["x"]), float(spot["z"])), float(spot["yaw"]))
	if drive.own != null and drive.own.shown_plan != state.car_plan:
		drive.own.apply_plan(state.car_plan)


func _process(delta: float) -> void:
	_find(delta)
	if drive.own != null:
		PhoneProp.mount(drive.own, {})
	_obstacle_wait -= delta
	if _obstacle_wait <= 0.0 and GameContext.net_mode != GameContext.Net.JOIN:
		_obstacle_wait = OBSTACLE_EVERY
		_share_obstacles()


## Hazard lights when the owner on foot comes close, and while [member _blink] runs.
func _find(delta: float) -> void:
	var own := drive.own
	if own == null:
		_near = false
		return
	if modes.mode == PlayerModeSwitch.Mode.FUSS and modes.avatar != null:
		var d := Vector2(own.position.x, own.position.z).distance_to(
			Vector2(modes.avatar.position.x, modes.avatar.position.z)
		)
		if d < FIND_RADIUS and not _near:
			_blink = maxf(_blink, FIND_TIME)
		_near = d < FIND_RESET and (_near or d < FIND_RADIUS)
	_blink = maxf(0.0, _blink - delta)
	own.parts.hazard(_blink > 0.0 and fmod(_blink, BLINK_S * 2.0) > BLINK_S)


## The own and the other players' parked cars keep the local AI traffic back (a guest's
## traffic comes from the server, which knows them itself).
func _share_obstacles() -> void:
	if _life.vehicles == null:
		return
	var points: Array[Vector2] = others.points()
	if drive.own != null:
		points.append(Vector2(drive.own.position.x, drive.own.position.z))
	_life.vehicles.extra_obstacles = points


func _on_entered(own: bool) -> void:
	client.request(
		func(id: int, player: String) -> Dictionary: return MobilMessage.board(id, player, own)
	)


func _on_left(own: bool, at: Vector2, yaw: float) -> void:
	if not own:
		return
	_blink = LOCK_TIME
	client.request(
		func(id: int, player: String) -> Dictionary:
			return MobilMessage.leave_car(id, player, at, yaw)
	)
