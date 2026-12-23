class_name DensityControl
extends Node
## Makes the options `citizen_density` and `traffic_density` work in the running game. More:
## cars and people are added in small steps. Less: cars leave where nobody looks, people are
## parked out of sight by [CitizenRecycler] ([member CitizenSpawner.wanted]).
## Guests see the traffic of the host; their own values apply on the next load.

## Interval of the steps (s) and cars moved per step.
const EVERY := 0.25
const CARS_PER_STEP := 6
## Cars closer than this (m) to the camera or a guest stay, even behind the back.
const KEEP_M := 40.0
## Cars further away than this (m) may vanish in view.
const NOTICE_M := 250.0

var _life: CityLife = null
var _wait := 0.0
## Work left since the last change of the options.
var _cars_open := false
var _people_open := false


## Attaches the control to [param life].
static func attach(life: CityLife) -> DensityControl:
	var node := DensityControl.new()
	node.name = "DensityControl"
	node._life = life
	life.add_child(node)
	return node


func _ready() -> void:
	set_process(false)
	Settings.changed.connect(_on_settings_changed)


func _on_settings_changed(section: StringName) -> void:
	if section != &"graphics":
		return
	_cars_open = true
	_people_open = true
	set_process(true)


## Works off the change once the city stands.
func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _life.pending_units() > 0:
		return
	_wait = EVERY
	if _people_open:
		_people_open = false
		_set_people()
	if _cars_open:
		_cars_open = _step_cars()
	set_process(_cars_open or _people_open)


## Cars the option asks for in this city.
func wanted_cars() -> int:
	return VehicleTraffic.count_for_lanes(
		_life.lanes.lane_length(),
		CityLife._config().max_vehicles,
		Settings.data.graphics.traffic_density
	)


func _set_people() -> void:
	var people := _life.citizens
	if people == null or people.mirrored:
		return
	people.set_wanted(
		CitizenSpawner.target_count(
			CityLife._config().max_citizens, Settings.data.graphics.citizen_density
		)
	)


## One step towards [method wanted_cars]; true while there is more to do.
func _step_cars() -> bool:
	var cars := _life.vehicles
	if cars == null or cars.mirrored or _life.lanes == null or _life.lanes.pieces.is_empty():
		return false
	var diff := wanted_cars() - StationCars.others(cars)
	if diff > 0:
		var before := cars.vehicles.size()
		var rng := RandomNumberGenerator.new()
		cars.spawn_lanes(mini(diff, CARS_PER_STEP), _life.router, _life.controller, rng)
		return cars.vehicles.size() > before  # no more room on the lanes: enough
	for vehicle: Vehicle in _unseen(cars, mini(-diff, CARS_PER_STEP)):
		cars.remove_vehicle(vehicle)
	return StationCars.others(cars) > wanted_cars()


## Up to [param count] cars nobody would miss, the farthest first.
func _unseen(cars: VehicleTraffic, count: int) -> Array[Vehicle]:
	var out: Array[Vehicle] = []
	if count <= 0:
		return out
	var cam := cars.get_viewport().get_camera_3d()
	var eye := Vector3.INF if cam == null else cam.global_position
	var far: Array = []  # [distance, vehicle]
	for vehicle: Vehicle in cars.vehicles:
		if StationCars.is_bay_car(vehicle):
			continue
		var at := vehicle.global_position
		var d := ActivityLevel.nearest(at, eye, cars.extra_origins)
		if d < KEEP_M or (cam != null and d < NOTICE_M and cam.is_position_in_frustum(at)):
			continue
		far.append([d, vehicle])
	far.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for entry: Array in far.slice(0, count):
		out.append(entry[1])
	return out
