class_name DriveController
extends Node
## The world's player car control: clicking an AI car takes it over.
## Keys (C, E, G, Esc) are handled by [PlayerModeSwitch], which calls [method start],
## [method take_center] and [method release].

## Driving started or stopped.
signal driving_changed(active: bool)

## Largest distance in SubViewport screen pixels for a hit.
const PICK_RADIUS: float = 60.0
## Largest mouse movement in pixels that still counts as a click.
const CLICK_MAX_MOVE: float = 6.0
## Half the edge length of the world map; the car may leave the grid.
const MAP_HALF: float = 5000.0

## The player car while driving.
var car: PlayerCar = null
## The last parked borrowed car (stays until another one is parked).
var parked: PlayerCar = null
## The own car while it stands ([OwnCar]); it never disappears.
var own: PlayerCar = null
## [member car] is the own car.
var driving_own: bool = false
## More collision boxes Vector3(x, z, yaw) around a point (parked city and remote cars).
var more_boxes: Callable = Callable()
## Mouse clicks pick a car (bird view only).
var picking: bool = true
## Driver's view from the seat instead of the follow camera; kept for the next car.
var inside_view: bool = false
## Crashes of the player's car with traffic and people.
var impact: CarImpact = null
var _camera: DebugCamera
var _city: CityLife
var _view: SubViewport
var _press: Vector2 = Vector2.ZERO
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Connects camera, city life ([CityLife]) and the render SubViewport.
func setup(camera: DebugCamera, city: CityLife, view: SubViewport) -> void:
	_camera = camera
	_city = city
	_view = view
	_rng.seed = CityLife.SEED
	impact = CarImpact.new(city, self)
	# Before the car's own step: what is knocked away must not push the car back.
	process_physics_priority = -10


func _physics_process(delta: float) -> void:
	if car != null and impact != null:
		impact.step(car, delta)


## Index of the point closest to the mouse and within the radius.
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
	for other: PlayerCar in [own, parked]:
		if other != null:
			out.append(Vector3(other.position.x, other.position.z, other.physics.yaw))
	if more_boxes.is_valid() and car != null:
		out.append_array(more_boxes.call(Vector2(car.position.x, car.position.z)))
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


## A mouse click in bird view picks a car; while driving the view key switches
## between follow camera and driver's view.
func _unhandled_input(event: InputEvent) -> void:
	if car != null and event.is_action_pressed("car_view"):
		get_viewport().set_input_as_handled()
		inside_view = not inside_view
		car.set_inside(inside_view)
		return
	if not picking:
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or car != null:
		return
	if mb.pressed:
		_press = mb.position
	elif mb.position.distance_to(_press) <= CLICK_MAX_MOVE:
		_take_at(_to_view(mb.position))


## Converts a window position into SubViewport pixels.
func _to_view(window_pos: Vector2) -> Vector2:
	var window: Vector2 = get_viewport().get_visible_rect().size
	return window_pos * Vector2(_view.size) / window


## Takes over the car in the screen center.
func take_center() -> void:
	_take_at(Vector2(_view.size) * 0.5)


## Takes over the car closest to the screen point.
func _take_at(view_pos: Vector2) -> void:
	var traffic: VehicleTraffic = _city.vehicles
	var points: Array[Vector2] = []
	for v: Vehicle in traffic.vehicles:
		var p3 := Vector3(v.position.x, 1.0, v.position.z)
		if _camera.is_position_behind(p3):
			points.append(Vector2(-1.0e6, -1.0e6))
		else:
			points.append(_camera.unproject_position(p3))
	var index: int = pick_index(points, view_pos, PICK_RADIUS)
	if index < 0:
		return
	start(traffic.vehicles[index])


## Replaces the AI car with the player car of the same type and colour at the same spot.
func start(vehicle: Vehicle) -> void:
	var pos: Vector2 = vehicle.driver.position()
	var h: Vector2 = vehicle.driver.heading()
	var color: Color = vehicle.color
	var typ: StringName = vehicle.typ
	_city.vehicles.remove_vehicle(vehicle)
	if impact != null:
		impact.repair()
	car = build_car(color, typ, pos, atan2(h.x, h.y))
	car.name = "PlayerCar"
	driving_own = false
	_drive_off()


## A new player car of [param typ] at [param pos] facing [param yaw], in the city.
func build_car(color: Color, typ: StringName, pos: Vector2, yaw: float) -> PlayerCar:
	var made := PlayerCar.new()
	_city.get_parent().add_child(made)
	made.setup(color, _city.lots, MAP_HALF, typ)
	made.walls = _city.walls
	made.place(pos, yaw)
	return made


## Puts the own car (parked) at [param pos] facing [param yaw]; builds it the first time.
## Nothing happens while it is driven.
func park_own(color: Color, pos: Vector2, yaw: float) -> void:
	if driving_own:
		return
	if own == null:
		own = build_car(color, VehicleModels.PLAYER_TYPE, pos, yaw)
		own.name = "OwnCar"
		own.park()
	elif Vector2(own.position.x, own.position.z).distance_to(pos) > 0.5:
		own.place(pos, yaw)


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


## Gets out: the car stays parked and keeps AI traffic at a distance.
## A previously parked car disappears, and an AI car spawns in its place.
## [param to_camera]: back to the free camera.
func release(to_camera: bool = true) -> void:
	if driving_own:
		own = car
		driving_own = false
	else:
		if parked != null:
			parked.queue_free()
			_city.vehicles.spawn_lanes(1, _city.router, _city.controller, _rng)
		parked = car
		_city.vehicles.obstacle = parked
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
