extends "res://tests/test_case.gd"
## Buildings with bays: cars stand inside, the gate goes up on a call, and the same holds for
## a guest who only sees where the cars are.

const STATION := "oeffentlich/feuerwache"
const STEP := 0.1
const NEW: Array[String] = [
	"wachen/bld_feuerwehr", "wachen/bld_polizei", "wachen/bld_rettungswache"
]
const HOSPITAL := "wachen/bld_klinik"


## City life with the test city's lanes and a fire station facing the middle of a long lane.
func _city() -> Dictionary:
	var controller := TestRealCity.controller()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var life := CityLife.new()
	life.vehicles = VehicleTraffic.new()
	life.add_child(life.vehicles)
	var lanes := TestRealCity.lanes()
	life.vehicles.spawn_lanes(2, LaneRouter.create(lanes, rng), controller, rng)
	return {"life": life, "controller": controller, "site": _site(lanes)}


## Fire station right of the longest straight lane, gates towards it.
func _site(lanes: LaneNet) -> GlbPlacement:
	var best := -1
	for i: int in lanes.pieces.size():
		var p := lanes.pieces[i]
		if p.kind == LaneNet.Kind.LANE and (best < 0 or p.length > lanes.pieces[best].length):
			best = i
	var mid := lanes.point_at(best, lanes.pieces[best].length * 0.4)
	var h := lanes.heading_at(best, lanes.pieces[best].length * 0.4)
	var right := Vector2(-h.y, h.x)
	var out := GlbPlacement.new()
	out.group = STATION.get_slice("/", 0)
	out.model = STATION.get_slice("/", 1)
	var at := Vector2(mid.x, mid.z) + right * 18.0
	out.transform = GlbPlacement.frame(at, h, -right, mid.y)
	return out


func _free(city: Dictionary) -> void:
	(city["life"] as Node).free()
	(city["controller"] as TrafficLightController).free()


func test_the_rules_name_gates_the_model_has() -> void:
	for key: String in NEW + ([STATION, "justiz/polizeiwache"] as Array[String]):
		var names := StationCars.gate_names(key)
		if not ClassDB.class_exists(StationCars.NATIVE):
			return
		assert_true(names.size() > 0, key)
		var parts := StationGates._parts(key)
		assert_true(parts["halle"] != null, "hall of %s" % key)
		for n: String in names:
			assert_true(parts.has(n), "%s without %s" % [key, n])
	assert_true(StationCars.rules("hochhaeuser/mt_wohn").is_empty())


func test_a_hospital_has_bays_without_gates_inside_its_outline() -> void:
	if not ClassDB.class_exists(StationCars.NATIVE):
		return
	assert_eq(StationCars.rules(HOSPITAL).size(), 2)
	assert_true(StationCars.gate_names(HOSPITAL).is_empty())
	# Its doors lie deep in the plot and must not cut the outline.
	assert_eq(BuildingAssets.rect(HOSPITAL), Rect2(-17.0, -12.5, 30.75, 26.25))
	assert_eq(BuildingAssets.entrances(HOSPITAL).size(), 4, "neither gates nor roof doors")


func test_room_doors_stay_out_of_the_near_stage() -> void:
	for key: String in NEW + ([HOSPITAL] as Array[String]):
		var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
		var leaves := InteriorLeaves.names(root)
		assert_true(leaves.size() >= 5, "room doors of %s" % key)
		for mi: Node in root.find_children("*_tuer_e?_*", "MeshInstance3D", true, false):
			assert_true(leaves.has(String(mi.name)), "%s is part of the facade" % mi.name)
		root.free()


func test_a_call_opens_the_gate_and_the_engine_leaves() -> void:
	var city := _city()
	var life: CityLife = city["life"]
	var traffic := life.vehicles
	if traffic.sim == null or not traffic.sim.has_method(&"set_stations"):
		_free(city)
		return
	var before := traffic.vehicles.size()
	var placed: Array[GlbPlacement] = [city["site"]]
	StationCars.attach(life, placed)
	assert_eq(traffic.vehicles.size(), before + 4)
	assert_eq(StationCars.others(traffic), before)
	var gates := traffic.get_node(StationCars.GATES) as StationGates
	var car := traffic.vehicles[before + 2]
	assert_eq(car.typ, &"emg_ambulance")
	for _i: int in 35:
		traffic.step(STEP)
	var home := Vector2(car.position.x, car.position.z)
	var far := home + Vector2(150.0, 0.0)
	traffic.sim.call(&"emergency", PackedFloat32Array([1.0, far.x, far.y]))
	for _i: int in 20:
		traffic.step(STEP)
		_show(traffic, gates)
	assert_true(gates.shares()[3] > 0.3, "gate of the ambulance goes up")
	assert_eq(gates.shares()[0], 0.0)
	for _i: int in 80:
		traffic.step(STEP)
		_show(traffic, gates)
	assert_true(home.distance_to(Vector2(car.position.x, car.position.z)) > 8.0, "has left")
	# The same place again changes nothing, another one moves the cars.
	StationCars.attach(life, placed)
	assert_eq(traffic.vehicles.size(), before + 4)
	StationCars.attach(life, [] as Array[GlbPlacement])
	assert_eq(traffic.vehicles.size(), before)
	assert_true(traffic.get_node_or_null(StationCars.GATES) == null)
	_free(city)


func test_the_gate_shuts_behind_a_car_a_player_took() -> void:
	var city := _city()
	var life: CityLife = city["life"]
	var traffic := life.vehicles
	if traffic.sim == null or not traffic.sim.has_method(&"take"):
		_free(city)
		return
	StationCars.attach(life, [city["site"]] as Array[GlbPlacement])
	var gates := traffic.get_node(StationCars.GATES) as StationGates
	var car := traffic.vehicles[4]
	assert_eq(car.typ, &"emg_ambulance")
	traffic.step(STEP)
	var number := TrafficFeed.car_id(car)
	var home := Vector2(car.position.x, car.position.z)
	traffic.sim.call(&"emergency", PackedFloat32Array([1.0, home.x + 150.0, home.y]))
	_run(traffic, gates, 20)
	assert_true(gates.shares()[3] > 0.3, "goes up")
	var at := Vector2(car.position.x, car.position.z)
	assert_eq(TakenTraffic.take(life, number, at), "")
	traffic.sim.call(&"emergency", PackedFloat32Array())
	_run(traffic, gates, 40)
	assert_eq(gates.shares()[3], 0.0, "shuts without its car")
	assert_true(TakenTraffic.restore(traffic, number))
	_run(traffic, gates, 40)
	var back := traffic.vehicles[traffic.vehicles.size() - 1]
	assert_eq(back.typ, &"emg_ambulance")
	assert_true(home.distance_to(Vector2(back.position.x, back.position.z)) < 0.2, "in its bay")
	assert_eq(gates.shares()[3], 0.0, "stays shut")
	var flags := CarSignals.of(traffic).flags
	assert_eq(flags[flags.size() - 1] & TrafficCodec.SIREN, 0, "no blue light")
	_free(city)


func _run(traffic: VehicleTraffic, gates: StationGates, steps: int) -> void:
	for _i: int in steps:
		traffic.step(STEP)
		_show(traffic, gates)


## What [CarSignals] would be told with a window.
func _show(traffic: VehicleTraffic, gates: StationGates) -> void:
	CarSignals.of(traffic).flags = traffic.sim.call(&"signal_flags")
	gates._process(STEP)
