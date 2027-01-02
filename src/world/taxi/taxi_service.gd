class_name TaxiService
extends Node
## Taxis for the player. At a stand ([TaxiView]) a taxi waits; at the kerb X hails one that
## drives up. E at the taxi opens the taxi map ([TaxiMap]); the server names the price and books
## the ride ([TaxiDesk]). The taxi drives the paid route ([TaxiTrip]) and lets the player out at
## the goal. V: back seat or view from behind; E or Esc: get out on the way (no refund).

enum Phase { IDLE, COMING, WAITING, CHOOSING, RIDING, LEAVING }

## Reach for boarding a taxi in m.
const BOARD_RADIUS := 5.5
## Getting out: this far to the right of the taxi, towards the kerb.
const EXIT_SIDE := 2.4
## A taxi driving off disappears at the end of its way or this far from the player.
const GONE_M := 140.0
## The taxi one hailed pulls up a few metres before the player; this close one can get in.
const HAILED_RADIUS := 15.0
## A hailed taxi waits this long for the player, in s.
const WAIT_SECONDS := 90.0

var state: Phase = Phase.IDLE
var view: TaxiView
var map: TaxiMap
var net: MobilNet
var _modes: PlayerModeSwitch
var _city: CityLife
var _hint: Label
var _trip: TaxiTrip = null
## The stand taxi used for the ride (hidden meanwhile); null for a hailed one.
var _stand_taxi: Node3D = null
var _inside := true
var _wait := 0.0
var _obstacle: Node3D = null
## Phase before the map opened (back to it when it closes without a ride).
var _before: Phase = Phase.IDLE
var _none: Array[Vehicle] = []
## A ride paid on the phone (NivOS Taxi app): the next taxi boarded drives it, no map.
var _booked: Dictionary = {}


## Taxis for [param world]: stands, map and service, wired to [param client].
static func wire(world: Node, p_net: MobilNet, client: GameClient, minimap: Minimap) -> void:
	if p_net == null or not TaxiTrip.available():
		return
	var scene := world.get_node("PixelViewport/SubViewport/Scene3D") as Node3D
	var life := scene.get_node("CityLife") as CityLife
	var service := TaxiService.new()
	service.name = "TaxiService"
	service.net = p_net
	service.view = TaxiView.new()
	service.view.name = "TaxiView"
	scene.add_child(service.view)
	service.view.build(p_net, life)
	service.map = TaxiMap.new(minimap)
	world.get_node("Hud").add_child(service.map)
	service.map.requested.connect(client.request)
	client.rejected.connect(service.map.show_refusal)
	client.taxi_answered.connect(service.answer)
	service.map.cancelled.connect(service._on_map_closed)
	world.add_child(service)
	service.setup(world.get_node("PlayerModeSwitch"), life, world.get_node("Hud/HintLabel"))


func setup(modes: PlayerModeSwitch, city: CityLife, hint: Label) -> void:
	_modes = modes
	_city = city
	_hint = hint
	_modes.board = board


## E on foot without a car in reach: a waiting taxi close by opens the map.
func board() -> bool:
	if _modes.avatar == null or state in [Phase.CHOOSING, Phase.RIDING]:
		return false
	var at := _modes.spot()
	var near := _waiting_near(at)
	if near == null:
		return false
	_stand_taxi = null if _trip != null and near == _trip.car else near
	if not _booked.is_empty():
		var trip := _booked
		_booked = {}
		_ride(trip)
		return true
	_before = state
	state = Phase.CHOOSING
	map.open()
	return true


## Answer of the server: the price, or the paid ride.
func answer(msg: Dictionary) -> void:
	match str(msg["typ"]):
		MobilMessage.TAXI_PREIS:
			map.show_offer(msg["angebot"])
		MobilMessage.TAXI_LOS:
			if state == Phase.CHOOSING:
				_ride(msg["fahrt"])
			elif state != Phase.RIDING:
				_phone_order(msg["fahrt"])


## Booked on the phone: a taxi drives up (unless one waits already); E gets in and goes.
func _phone_order(trip: Dictionary) -> void:
	_booked = trip
	if state in [Phase.IDLE, Phase.LEAVING]:
		_hail()
	if state == Phase.WAITING:
		_say("Fahrt bezahlt: %s · F: einsteigen" % TaxiMap.offer_text(trip))
	elif state == Phase.IDLE:
		_say("Fahrt bezahlt · am Straßenrand X: Taxi rufen")


func _unhandled_input(event: InputEvent) -> void:
	if state == Phase.RIDING:
		var motion := event as InputEventMouseMotion
		if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			TaxiSeat.look(_trip.car, motion.screen_relative * AvatarController.MOUSE_SPEED, false)
		elif event.is_action_pressed("car_view") or event.is_action_pressed("toggle_view"):
			_inside = not _inside
			_trip.car.set_inside(_inside)
		elif not _inside and VehicleZoom.take(event, false, get_tree()):
			pass
		elif TaxiSeat.wants_out(event):
			_trip.halt()
			_get_out()
		else:
			return
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("taxi_call") and _modes.mode == PlayerModeSwitch.Mode.FUSS:
		get_viewport().set_input_as_handled()
		_hail()


func _physics_process(delta: float) -> void:
	var traffic := _city.vehicles
	if traffic != null:
		traffic.local_obstacles = _cars(true)
	if _trip == null:
		return
	if state in [Phase.COMING, Phase.RIDING, Phase.LEAVING]:
		if state == Phase.RIDING:
			var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
			TaxiSeat.look(_trip.car, stick * AvatarController.STICK_SPEED * delta, true)
		var points := PackedVector2Array()
		if traffic != null:
			points.append_array(traffic.extra_obstacles)
			if is_instance_valid(traffic.obstacle):
				points.append(Vector2(traffic.obstacle.position.x, traffic.obstacle.position.z))
		for n: Node3D in _cars(false):
			points.append(Vector2(n.global_position.x, n.global_position.z))
		_trip.step(delta, traffic.vehicles if traffic != null else _none, points)
	match state:
		Phase.COMING:
			if _trip.arrived:
				state = Phase.WAITING
				_wait = WAIT_SECONDS
				_say("Dein Taxi ist da · F: einsteigen")
		Phase.WAITING:
			_wait -= delta
			# A paid ride keeps its taxi waiting.
			if _wait <= 0.0 and _booked.is_empty():
				_drive_off()
		Phase.RIDING:
			if _trip.arrived:
				_get_out()
		Phase.LEAVING:
			var far := _modes.spot().distance_to(_trip.car.physics.position) > GONE_M
			if _trip.arrived or far:
				_end()


## X at the kerb: a taxi drives up from a little way off.
func _hail() -> void:
	if state == Phase.LEAVING:
		_end()
	if state != Phase.IDLE:
		_say("Ein Taxi ist schon unterwegs")
		return
	var at := _modes.spot()
	var way := net.taxi_approach(at)
	if way.is_empty():
		_say("Hier hält kein Taxi · stell dich an den Straßenrand")
		return
	var points: Array = way["punkte"]
	var first := Vector2(points[0][0], points[0][1])
	var next := Vector2(points[1][0], points[1][1]) if points.size() > 1 else at
	var dir := (next - first).normalized()
	var lane := float((way.get("spuren", []) as Array).front()) if way.has("spuren") else 1.8
	var right := Vector2(-dir.y, dir.x)
	_trip = TaxiTrip.make(_city.get_parent(), first + right * lane, atan2(dir.x, dir.y))
	_trip.begin(way)
	state = Phase.COMING
	_say("Taxi gerufen · es kommt gleich")


## The paid ride {punkte, meter, preis, ziel}: the player gets in, the taxi drives.
func _ride(trip: Dictionary) -> void:
	if _stand_taxi != null:
		if _trip != null:
			_trip.remove()
		var yaw := _stand_taxi.rotation.y
		var at := Vector2(_stand_taxi.position.x, _stand_taxi.position.z)
		_trip = TaxiTrip.make(_city.get_parent(), at, yaw)
		_stand_taxi.visible = false
	map.visible = false
	_trip.car.set_inside(_inside)
	_trip.car.look = Vector2.ZERO
	_trip.begin(trip)
	_modes.start_ride(_trip.car, _trip.car.camera)
	if _city.vehicles != null:
		_obstacle = _city.vehicles.obstacle
		_city.vehicles.obstacle = _trip.car
	state = Phase.RIDING
	_say("Fahrt bezahlt: %s · V: Innen/Außen · F: aussteigen" % TaxiMap.offer_text(trip))


func _get_out() -> void:
	var yaw := _trip.car.physics.yaw
	_modes.end_ride(_trip.kerb(EXIT_SIDE), yaw)
	if _city.vehicles != null:
		_city.vehicles.obstacle = _obstacle
	_trip.car.camera.current = false
	_drive_off()


## The taxi leaves; a stand taxi shows up at its stand again.
func _drive_off() -> void:
	if _stand_taxi != null:
		_stand_taxi.visible = true
		_stand_taxi = null
	var way := net.taxi_leave(_trip.car.physics.position, _trip.car.physics.yaw)
	if way.is_empty():
		_end()
		return
	_trip.begin(way)
	state = Phase.LEAVING


func _end() -> void:
	if _trip != null:
		_trip.remove()
	_trip = null
	state = Phase.IDLE


## Map closed without a ride: the taxi keeps waiting.
func _on_map_closed() -> void:
	if state != Phase.CHOOSING:
		return
	state = _before
	_stand_taxi = null


## Distance from [param at] to the taxi E would board there; INF without one.
func distance(at: Vector2) -> float:
	var car := _waiting_near(at)
	if car == null:
		return INF
	return CarBoxHit.distance_to(at, Vector3(car.position.x, car.position.z, car.rotation.y))


## A waiting taxi (hailed or at a stand) within reach of [param at]; null without one.
func _waiting_near(at: Vector2) -> Node3D:
	if state == Phase.WAITING and _trip != null:
		var spot := _trip.car.physics.position
		if at.distance_to(spot) <= HAILED_RADIUS:
			return _trip.car
	if state in [Phase.IDLE, Phase.LEAVING, Phase.WAITING]:
		return view.nearest(at, BOARD_RADIUS)
	return null


## The waiting taxis and, with [param own], the driving one (obstacles for the AI cars).
func _cars(own: bool) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for t: Node3D in view.taxis:
		if t.visible:
			out.append(t)
	if own and _trip != null and is_instance_valid(_trip.car):
		out.append(_trip.car)
	return out


func _say(text: String) -> void:
	if _hint != null:
		InputHint.attach(_hint, text, text)
