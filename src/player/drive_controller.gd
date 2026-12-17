class_name DriveController
extends Node
## The world's player car control. Getting in and out (C, E) is handled by
## [PlayerModeSwitch], which calls [method start], [method resume] and [method release].

## Driving started or stopped.
signal driving_changed(active: bool)

## Half the edge length of the world map; the car may leave the grid.
const MAP_HALF: float = 5000.0

## The player car while driving.
var car: PlayerCar = null
## The last parked player car (stays until another one is parked).
var parked: PlayerCar = null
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
	return out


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
	var color: Color = vehicle.color
	var typ: StringName = vehicle.typ
	_city.vehicles.remove_vehicle(vehicle)
	if impact != null:
		impact.repair()
	car = PlayerCar.new()
	car.name = "PlayerCar"
	_city.get_parent().add_child(car)
	car.setup(color, _city.lots, MAP_HALF, typ)
	car.walls = _city.walls
	car.place(pos, atan2(h.x, h.y))
	car.set_inside(inside_view)
	_city.vehicles.obstacle = car
	_camera.process_mode = Node.PROCESS_MODE_DISABLED
	car.camera.make_current()
	driving_changed.emit(true)


## Gets out: the car stays parked and keeps AI traffic at a distance.
## A previously parked car disappears, and an AI car spawns in its place.
## [param to_camera]: back to the start camera (editor).
func release(to_camera: bool = true) -> void:
	if parked != null:
		parked.queue_free()
		_city.vehicles.spawn_lanes(1, _city.router, _city.controller, _rng)
	parked = car
	car = null
	if impact != null:
		impact.stop()
	parked.park()
	_city.vehicles.obstacle = parked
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
	car.unpark()
	car.set_inside(inside_view)
	_city.vehicles.obstacle = car
	_camera.process_mode = Node.PROCESS_MODE_DISABLED
	driving_changed.emit(true)
	return true
