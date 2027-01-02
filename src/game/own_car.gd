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
## Located from the phone: the horn sounds only this close to the player (m).
const HORN_RANGE := 80.0
const SUNK := "Dein Auto liegt im Wasser. Der Abschleppdienst holt es (Handy, Karte)."

var client: GameClient
var modes: PlayerModeSwitch
var drive: DriveController
var city: ParkedCars
var others: RemoteParkedCars
var _life: CityLife
var _net: MobilNet
var _color := Color.WHITE
## The parked-car setting the city cars were built with ([ParkingSetting]); {} = not yet.
var _built: Dictionary = {}
var _near := false
var _blink := 0.0
## Its owner knows that it sank.
var _told := false
var _obstacle_wait := 0.0
## The car last got into and its number in the traffic, until the server refuses it.
var _asked: Array = []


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
	client.taxi_answered.connect(_on_answer)
	client.parked_received.connect(others.set_spot)
	client.car_received.connect(others.set_plan)
	client.rejected.connect(_on_refused)
	client.players_changed.connect(_on_players)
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
	if state.parking != _built and _net != null:
		_built = state.parking.duplicate()
		var hour := fmod(state.clock_seconds / 3600.0, 24.0)
		var density := float(_built["dichte"]) if int(_built["an"]) == 1 else 0.0
		_net.set_kerb_blocked(ParkedSpotFilter.points(_life))
		city.build(_net.parked_cars(hour, OwnCarRules.PARK_SEED, density))
		if _life != null:
			NativeTraffic.set_parked(_life.vehicles, city.poses)
	var people := _life.citizens
	if people != null and people.parked_cars.size() != city.poses.size():
		people.set_parked_cars(PackedVector3Array(city.poses))
	var spot := OwnCarRules.parked_spot(state.life)
	if spot.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = state.player_id.hash()
	_color = VehicleParts.random_color(rng)
	var at := Vector2(float(spot["x"]), float(spot["z"]))
	var typ := TuningRules.car_type(state.car_plan)
	drive.park_own(_color, at, float(spot["yaw"]), typ, float(spot.get("hoehe", INF)))
	if drive.own != null and drive.own.shown_plan != state.car_plan:
		drive.own.apply_plan(state.car_plan)


func _process(delta: float) -> void:
	_find(delta)
	if drive.own != null:
		PhoneProp.mount(drive.own, {})
		_tell_sunk(drive.own.water)
	_obstacle_wait -= delta
	if _obstacle_wait <= 0.0 and GameContext.net_mode != GameContext.Net.JOIN:
		_obstacle_wait = OBSTACLE_EVERY
		_share_obstacles()


## Once the driver is out of the sinking car: who fetches it.
func _tell_sunk(water: CarWater) -> void:
	var sunk := water != null and water.engine_dead()
	if sunk and not _told and modes.mode == PlayerModeSwitch.Mode.FUSS:
		_told = true
		_notice(SUNK)
	elif not sunk:
		_told = false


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


## A server that knows [TakenCar] says itself when standing cars go; with an older one they go
## with their player's figure.
func _on_players(list: Array) -> void:
	if not client.state.taken_net:
		others.keep_only(list)


func _on_entered(own: bool) -> void:
	var taken := {} if own or not client.state.taken_net else TakenCar.of(drive.car)
	var again := drive.parked == null
	var number := drive.number if client.state.numbers_net and not own else -1
	_asked = [drive.car, number]
	client.request(
		func(id: int, player: String) -> Dictionary:
			return MobilMessage.board(id, player, own, taken, again, number)
	)


## Somebody else was faster ([TakenTraffic]): out again, and the car is gone.
func _on_refused(code: String, text: String) -> void:
	if code != TakenTraffic.ERR_GONE or _asked.is_empty():
		return
	var car: Variant = _asked[0]
	var number: int = _asked[1]
	_asked = []
	if is_instance_valid(car) and car == drive.car:
		drive.vanishes = true
		modes.leave_car()
	elif is_instance_valid(car) and car == drive.parked:
		drive.parked.queue_free()
		drive.parked = null
	# In the traffic of this guest again; the server says whether and where it is to be seen.
	if number >= 0:
		TakenTraffic.restore(_life.vehicles, number)
	_notice(text)


func _notice(text: String) -> void:
	var session := get_parent().get_node_or_null("GameSession") as GameSession
	if session != null:
		session.show_notice(text)


func _on_left(own: bool, at: Vector2, yaw: float) -> void:
	if not own:
		return
	_blink = LOCK_TIME
	client.request(
		func(id: int, player: String) -> Dictionary:
			return MobilMessage.leave_car(id, player, at, yaw)
	)


## Located from the phone (`auto_ort`): hazard lights, and the horn when the player is close.
func _on_answer(msg: Dictionary) -> void:
	if str(msg["typ"]) != MobilMessage.AUTO_ORT or drive.own == null:
		return
	_blink = FIND_TIME
	var at := Vector2(drive.own.position.x, drive.own.position.z)
	if at.distance_to(modes.spot()) <= HORN_RANGE and drive.own.horn != null:
		drive.own.horn.play()
