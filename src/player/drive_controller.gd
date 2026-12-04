class_name DriveController
extends Node
## Spielerauto-Steuerung der Welt: Ein Klick auf ein KI-Auto übernimmt es.
## Tasten (C, E, G, Esc) wertet [PlayerModeSwitch] aus und ruft [method start],
## [method take_center] und [method release].

## Das Fahren hat begonnen oder aufgehört.
signal driving_changed(active: bool)

## Größter Abstand in Bildschirmpixeln der SubViewport für einen Treffer.
const PICK_RADIUS: float = 60.0
## Größte Mausbewegung in Pixeln, die noch als Klick zählt.
const CLICK_MAX_MOVE: float = 6.0
## Halbe Kantenlänge der Weltkarte; das Auto darf das Raster verlassen (W2.6).
const MAP_HALF: float = 5000.0

## Das Spielerauto, solange gefahren wird.
var car: PlayerCar = null
## Das zuletzt abgestellte Spielerauto (bleibt stehen, bis ein anderes abgestellt wird).
var parked: PlayerCar = null
## Mausklicks wählen ein Auto (nur im Vogel-Modus).
var picking: bool = true
var _camera: DebugCamera
var _city: CityLife
var _view: SubViewport
var _press: Vector2 = Vector2.ZERO
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Verbindet Kamera, Stadtleben ([CityLife]) und die Render-SubViewport.
func setup(camera: DebugCamera, city: CityLife, view: SubViewport) -> void:
	_camera = camera
	_city = city
	_view = view
	_rng.seed = CityLife.SEED


## Index des Punkts, der der Maus am nächsten liegt und innerhalb des Radius.
static func pick_index(points: Array[Vector2], mouse: Vector2, radius: float) -> int:
	var best: int = -1
	var best_dist: float = radius
	for i: int in points.size():
		var d: float = points[i].distance_to(mouse)
		if d <= best_dist:
			best = i
			best_dist = d
	return best


## Jede Frame: dem Spielerauto die Hindernisse (andere Autos, Bürger:innen) geben.
func _process(_delta: float) -> void:
	if car == null:
		return
	car.car_centers = _car_centers()
	car.ped_centers = _ped_centers()


## Mittelpunkte aller KI-Autos in der xz-Ebene; leer ohne Stadt.
func _car_centers() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if _city == null or _city.vehicles == null:
		return out
	for v: Vehicle in _city.vehicles.vehicles:
		out.append(Vector2(v.position.x, v.position.z))
	return out


## Mittelpunkte der Bürger:innen und ihrer Hunde in der xz-Ebene; leer ohne Stadt.
func _ped_centers() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if _city == null or _city.citizens == null:
		return out
	for c: Citizen in _city.citizens.citizens:
		out.append(Vector2(c.brain.position.x, c.brain.position.y))
		if c.dog != null:
			out.append(Vector2(c.dog.pos.x, c.dog.pos.y))
	return out


## Mausklick im Vogel-Modus wertet ein Auto aus.
func _unhandled_input(event: InputEvent) -> void:
	if not picking:
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or car != null:
		return
	if mb.pressed:
		_press = mb.position
	elif mb.position.distance_to(_press) <= CLICK_MAX_MOVE:
		_take_at(_to_view(mb.position))


## Rechnet eine Fensterposition in Pixel der SubViewport um.
func _to_view(window_pos: Vector2) -> Vector2:
	var window: Vector2 = get_viewport().get_visible_rect().size
	return window_pos * Vector2(_view.size) / window


## Übernimmt das Auto in der Bildmitte.
func take_center() -> void:
	_take_at(Vector2(_view.size) * 0.5)


## Übernimmt das Auto, das dem Bildpunkt am nächsten liegt.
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


## Ersetzt das KI-Auto durch das Spielerauto an derselben Stelle.
func start(vehicle: Vehicle) -> void:
	var pos: Vector2 = vehicle.driver.position()
	var h: Vector2 = vehicle.driver.heading()
	var color: Color = vehicle.color
	_city.vehicles.remove_vehicle(vehicle)
	car = PlayerCar.new()
	car.name = "PlayerCar"
	_city.get_parent().add_child(car)
	car.setup(color, _city.lots, MAP_HALF)
	car.walls = _city.walls
	car.place(pos, atan2(h.x, h.y))
	_city.vehicles.obstacle = car
	_camera.process_mode = Node.PROCESS_MODE_DISABLED
	car.camera.make_current()
	driving_changed.emit(true)


## Steigt aus: das Auto bleibt abgestellt stehen und hält den KI-Verkehr auf Abstand.
## Ein früher abgestelltes Auto verschwindet, dafür kommt ein KI-Auto nach.
## [param to_camera]: freie Kamera zurück.
func release(to_camera: bool = true) -> void:
	if parked != null:
		parked.queue_free()
		_city.vehicles.spawn_lanes(1, _city.router, _city.controller, _rng)
	parked = car
	car = null
	parked.park()
	_city.vehicles.obstacle = parked
	if to_camera:
		_camera.process_mode = Node.PROCESS_MODE_INHERIT
		_camera.make_current()
	driving_changed.emit(false)


## Steigt wieder in das abgestellte Auto; false, wenn keins da ist.
func resume() -> bool:
	if parked == null:
		return false
	car = parked
	parked = null
	car.unpark()
	_city.vehicles.obstacle = car
	_camera.process_mode = Node.PROCESS_MODE_DISABLED
	driving_changed.emit(true)
	return true
