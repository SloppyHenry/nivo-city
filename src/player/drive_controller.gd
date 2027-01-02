class_name DriveController
extends Node
## The world's player car control. Getting in and out (C, E) is handled by
## [PlayerModeSwitch], which calls [method start], [method resume] and [method release].

## Driving started or stopped.
signal driving_changed(active: bool)

## Half the edge length of the world map; the car may leave the grid.
const MAP_HALF: float = 5000.0
## A car left in the water may drift this far from the spot the server knows (m).
const AFLOAT := 40.0

## The player car while driving.
var car: PlayerCar = null
## The last parked borrowed car (stays until another one is parked).
var parked: PlayerCar = null
## The own car while it stands ([OwnCar]); it never disappears.
var own: PlayerCar = null
## Number of [member car] in the traffic it was just taken from ([TakenTraffic]), else -1.
var number: int = -1
## Getting out of [member car] leaves nothing standing: the server refused it, or a guest
## started in it and the server never heard of it.
var vanishes: bool = false
## [member car] is the own car.
var driving_own: bool = false
## More collision boxes Vector3(x, z, yaw) around a point (parked city and remote cars).
var more_boxes: Callable = Callable()
## Driver's view from the seat instead of the follow camera; kept for the next car.
var inside_view: bool = false
## Crashes of the player's car with traffic and people.
var impact: CarImpact = null
var _camera: DebugCamera
var _city: CityLife
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Connects start camera, city life ([CityLife]) and the render SubViewport.
func setup(camera: DebugCamera, city: CityLife, view: SubViewport) -> void:
	_camera = camera
	_city = city
	assert(view != null)
	_rng.seed = CityLife.SEED
	impact = CarImpact.new(city, self)
	# Before the car's own step: what is knocked away must not push the car back.
	process_physics_priority = -10


func _physics_process(delta: float) -> void:
	if car != null and impact != null:
		impact.step(car, delta)


## Index of the point closest to [param mouse] and within the radius, otherwise −1.
static func pick_index(points: Array[Vector2], mouse: Vector2, radius: float) -> int:
	var best: int = -1
	var best_dist: float = radius
	for i: int in points.size():
		var d: float = points[i].distance_to(mouse)
		if d <= best_dist:
			best = i
			best_dist = d
	return best


## Every frame: gives the player car its obstacles (other cars, citizens).
func _process(_delta: float) -> void:
	if car == null:
		return
	car.car_poses = _car_poses()
	car.ped_centers = _ped_centers()


## Poses Vector3(x, z, yaw) of all AI cars; empty without a city.
func _car_poses() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if _city == null or _city.vehicles == null:
		return out
	var flying := impact.knocked if impact != null else PackedByteArray()
	var list := _city.vehicles.vehicles
	for i: int in list.size():
		if i < flying.size() and flying[i] == 2:
			continue
		out.append_array(list[i].hit_boxes())
	if car != null:
		out.append_array(standing_boxes(Vector2(car.position.x, car.position.z)))
	return out


## Standing cars near [param at] as Vector3(x, z, yaw): the own and the borrowed one, parked
## city cars and those of other players.
func standing_boxes(at: Vector2) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for other: PlayerCar in [own, parked]:
		if other != null:
			out.append(Vector3(other.position.x, other.position.z, other.physics.yaw))
	if more_boxes.is_valid():
		out.append_array(more_boxes.call(at))
	return out


## Where the player stands after getting out of the car left at [param at] facing
## [param yaw]: beside the door if there is room, never in a wall or another car.
func exit_spot(at: Vector2, yaw: float) -> Vector2:
	for other: PlayerCar in [own, parked]:
		if other != null and other.water.engine_dead() and other.physics.position == at:
			return other.water.way_out()
	var usual := at + Vector2(cos(yaw), -sin(yaw)) * PlayerModeSwitch.EXIT_SIDE
	if _city == null or _city.solids == null:
		return usual
	var half := Vector2.ZERO
	var y := 0.0
	var boxes := PackedVector3Array()
	for other: PlayerCar in [own, parked]:
		if other != null and other.physics.position.distance_to(at) < 0.5:
			half = other.half_size()
			y = other.position.y
	for box: Vector3 in CarReach.boxes_near(_city.vehicles, standing_boxes, at):
		if Vector2(box.x, box.y).distance_to(at) > 0.5:
			boxes.append(box)
	var pose := Vector3(at.x, at.y, yaw)
	return _city.solids.exit_spot(pose, half, PlayerModeSwitch.EXIT_SIDE, y, boxes)


## Centers of the citizens and their dogs in the xz plane; empty without a city.
func _ped_centers() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if _city == null or _city.citizens == null:
		return out
	if impact != null and impact.people_live():
		return out
	for c: Citizen in _city.citizens.citizens:
		out.append(Vector2(c.brain.position.x, c.brain.position.y))
		if c.dog != null:
			out.append(Vector2(c.dog.pos.x, c.dog.pos.y))
	return out


## While driving the view key (V, G or the View button) switches between follow camera
## and driver's view.
func _unhandled_input(event: InputEvent) -> void:
	var key := event.is_action_pressed("car_view") or event.is_action_pressed("toggle_view")
	if car != null and key:
		get_viewport().set_input_as_handled()
		inside_view = not inside_view
		car.set_inside(inside_view)


## Replaces the AI car with the player car of the same type and colour at the same spot.
func start(vehicle: Vehicle) -> void:
	var pos: Vector2 = vehicle.driver.position()
	var h: Vector2 = vehicle.driver.heading()
	var yaw := atan2(h.x, h.y)
	if _city.vehicles.mirrored:  # a guest's own simulation rests: where the car is shown
		pos = Vector2(vehicle.position.x, vehicle.position.z)
		yaw = vehicle.rotation.y
	var color: Color = vehicle.color
	var typ: StringName = vehicle.typ
	number = TrafficFeed.car_id(vehicle)
	_city.vehicles.remove_vehicle(vehicle)
	if impact != null:
		impact.repair()
	car = build_car(color, typ, pos, yaw)
	car.name = "PlayerCar"
	driving_own = false
	_drive_off()


## A new player car of [param typ] at [param pos] facing [param yaw], in the city.
func build_car(color: Color, typ: StringName, pos: Vector2, yaw: float) -> PlayerCar:
	var made := PlayerCar.new()
	_city.get_parent().add_child(made)
	made.setup(color, _city.lots, MAP_HALF, typ)
	TakenCar.mark(made, typ, color)
	made.walls = _city.walls
	made.solids = _city.solids
	made.place(pos, yaw)
	return made


## Puts the own car (parked) at [param pos] facing [param yaw]; builds it the first time and
## when the player took another car ([param typ]). [param near]: its level in a car park.
## Nothing happens while it is driven.
func park_own(
	color: Color,
	pos: Vector2,
	yaw: float,
	typ: StringName = VehicleModels.PLAYER_TYPE,
	near: float = INF
) -> void:
	if driving_own:
		return
	if own != null and own.model.typ != typ:
		own.queue_free()
		own = null
	if own == null:
		own = build_car(color, typ, pos, yaw)
		own.name = "OwnCar"
		own.place(pos, yaw, near)
		own.park()
	elif own.water.engine_dead() and own.physics.position.distance_to(pos) < AFLOAT:
		return  # it drifts on from where it was left
	elif Vector2(own.position.x, own.position.z).distance_to(pos) > 0.5:
		own.place(pos, yaw, near)


## Gets into the own parked car; false if there is none.
func resume_own() -> bool:
	if own == null:
		return false
	car = own
	own = null
	driving_own = true
	car.unpark()
	_drive_off()
	return true


## Camera, traffic and view for the car now in [member car].
func _drive_off() -> void:
	car.set_inside(inside_view)
	_city.vehicles.obstacle = car
	_camera.process_mode = Node.PROCESS_MODE_DISABLED
	car.camera.make_current()
	driving_changed.emit(true)


## The player is put at [param pos]: with [param seated] the car comes along. Otherwise it must
## not end at their feet, often a house door: a car taken over drives on in the traffic, the
## own one stays where it is.
func bring(pos: Vector2, yaw: float, seated: bool) -> void:
	if car == null:
		return
	if seated:
		car.place(pos, yaw)
	elif not driving_own and not vanishes:
		give_back()


## [member car] goes back into the traffic shown; what is driven here is gone after getting out.
func give_back() -> void:
	TakenTraffic.restore(_city.vehicles, number)
	number = -1
	vanishes = true


## Gets out: the car stays parked and keeps AI traffic at a distance.
## A previously parked car disappears, and an AI car spawns in its place.
## [param to_camera]: back to the start camera (editor).
func release(to_camera: bool = true) -> void:
	number = -1
	if driving_own:
		own = car
		driving_own = false
	elif vanishes:
		car.queue_free()
		_city.vehicles.obstacle = parked
	else:
		if parked != null:
			parked.queue_free()
			if not _city.vehicles.mirrored:  # a guest's traffic comes from the server
				_city.vehicles.spawn_lanes(1, _city.router, _city.controller, _rng)
		parked = car
		_city.vehicles.obstacle = parked
	vanishes = false
	var left := car
	car = null
	if impact != null:
		impact.stop()
	left.park()
	if to_camera:
		_camera.process_mode = Node.PROCESS_MODE_INHERIT
		_camera.make_current()
	driving_changed.emit(false)


## Gets back into the parked car; false if there is none.
func resume() -> bool:
	if parked == null:
		return false
	car = parked
	parked = null
	driving_own = false
	car.unpark()
	_drive_off()
	return true
