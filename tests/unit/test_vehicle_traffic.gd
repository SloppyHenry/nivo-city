extends "res://tests/test_case.gd"
## Tests für VehicleTraffic: Autos werden erzeugt, fahren und halten Abstand.

## Fester Simulationsschritt in Sekunden.
const STEP: float = 0.1
## Anzahl der Autos pro Test.
const COUNT: int = 12
## Simulationsdauer in Sekunden.
const SIM_SECONDS: float = 90.0
## Mindest-Strecke, die ein Auto zurücklegen muss.
const MOVE_MIN: float = 20.0
## Mindestabstand zweier Autos während der Simulation in m.
const APART_MIN: float = 1.0
## Mindestabstand beim Spawnen in m (knapp unter MIN_SPAWN_DISTANCE).
const SPAWN_MIN: float = 7.9
## Toleranz für Pose und Lücke.
const POSE_TOL: float = 0.01
## Toleranz für die Lücke vor und nach dem Schritt.
const GAP_TOL: float = 0.001
## Abstand des Hindernisses vor dem Auto in m.
const OBSTACLE_DIST: float = 8.0
## Zahl der Autos im Schritt-Lücken-Test.
const PAIR_COUNT: int = 3
## Tempo, das alle drei Fahrer setzen (m/s); klein genug, dass keiner wegen
## des Vordermanns oder der Ampel darunter bleibt
const DRIVE_SPEED: float = 3.0
## Seed für alle Tests; hält in 90 s Simulation alle nicht-geistigen
## Autos über 1 m auseinander.
const SEED: int = 6


## Netz, Graph, Ampel und Zufall mit festem Seed.
func _base(seed_value: int) -> Dictionary:
	var controller := TestRealCity.controller()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var router := LaneRouter.create(TestRealCity.lanes(), rng)
	return {"graph": router, "controller": controller, "rng": rng}


## Welt mit eingehängter Traffic und [constant COUNT] Autos.
func _world(seed_value: int) -> Dictionary:
	var base := _base(seed_value)
	var root := Node.new()
	var traffic := VehicleTraffic.new()
	root.add_child(traffic)
	traffic.spawn_lanes(COUNT, base["graph"], base["controller"], base["rng"])
	return {
		"controller": base["controller"],
		"traffic": traffic,
		"root": root,
	}


## Die Zielanzahl folgt der Dichte und wird nach oben begrenzt.
func test_target_count() -> void:
	assert_eq(VehicleTraffic.target_count(24, 1.0), 24, "volle Dichte")
	assert_eq(VehicleTraffic.target_count(24, 0.5), 12, "halbe Dichte")
	assert_eq(VehicleTraffic.target_count(24, 0.25), 6, "viertel Dichte")
	assert_eq(VehicleTraffic.target_count(24, 3.0), 24, "Dichte über 1")


## Der Spawner hängt die Autos ein; jedes hat einen Körper und alle hängen.
func test_spawn_creates_vehicles() -> void:
	var world := _world(SEED)
	var traffic: VehicleTraffic = world["traffic"]
	assert_true(traffic.vehicles.size() >= 8, "mindestens 8 Autos")
	assert_true(traffic.vehicles.size() <= COUNT, "höchstens 12 Autos")
	assert_eq(traffic.get_child_count(), traffic.vehicles.size(), "alle eingehängt")
	for vehicle: Vehicle in traffic.vehicles:
		assert_true(vehicle.body != null, "Auto hat einen Körper")
	(world["root"] as Node).free()
	(world["controller"] as TrafficLightController).free()


## Je zwei Autos stehen nach dem Spawnen mindestens 7.9 m auseinander.
func test_spawn_distance() -> void:
	var world := _world(SEED)
	var traffic: VehicleTraffic = world["traffic"]
	for i: int in traffic.vehicles.size():
		for j: int in range(i + 1, traffic.vehicles.size()):
			var a: Vector2 = traffic.vehicles[i].driver.position()
			var b: Vector2 = traffic.vehicles[j].driver.position()
			assert_true(a.distance_to(b) >= SPAWN_MIN, "Spawn-Abstand ≥ 7.9 m")
	(world["root"] as Node).free()
	(world["controller"] as TrafficLightController).free()


## Nach einem Schritt folgt die Node-Pose exakt dem Fahrer.
func test_pose_matches_driver() -> void:
	var world := _world(SEED)
	var traffic: VehicleTraffic = world["traffic"]
	traffic.step(STEP)
	for vehicle: Vehicle in traffic.vehicles:
		var p: Vector2 = vehicle.driver.position()
		assert_true(absf(vehicle.position.x - p.x) <= POSE_TOL, "x folgt dem Fahrer")
		assert_true(absf(vehicle.position.z - p.y) <= POSE_TOL, "z folgt dem Fahrer")
		var h: Vector2 = vehicle.driver.heading()
		assert_true(
			angle_difference(vehicle.rotation.y, atan2(h.x, h.y)) < POSE_TOL,
			"Blick folgt dem Heading"
		)
	(world["root"] as Node).free()
	(world["controller"] as TrafficLightController).free()


## Nach 90 s fährt mindestens ein Auto über 20 m; nicht-geistige Autos bleiben
## unterinander mehr als 1 m auseinander (Paare mit Geist zählen nicht).
func test_vehicles_drive_and_stay_apart() -> void:
	var world := _world(SEED)
	var traffic: VehicleTraffic = world["traffic"]
	var controller: TrafficLightController = world["controller"]
	var starts: Array[Vector3] = []
	for vehicle: Vehicle in traffic.vehicles:
		starts.append(vehicle.position)
	var moved_any: bool = false
	var min_gap: float = INF
	for _step: int in int(SIM_SECONDS / STEP):
		controller.tick(STEP)
		traffic.step(STEP)
		for i: int in traffic.vehicles.size():
			if starts[i].distance_to(traffic.vehicles[i].position) > MOVE_MIN:
				moved_any = true
		for i: int in traffic.vehicles.size():
			for j: int in range(i + 1, traffic.vehicles.size()):
				var a: Vehicle = traffic.vehicles[i]
				var b: Vehicle = traffic.vehicles[j]
				if a.driver.ghost or b.driver.ghost:
					continue
				var g: float = Vector2(a.position.x, a.position.z).distance_to(
					Vector2(b.position.x, b.position.z)
				)
				min_gap = minf(min_gap, g)
	assert_true(moved_any, "mindestens ein Auto fährt über 20 m")
	assert_true(min_gap > APART_MIN, "Abstand aller Autos bleibt über 1 m")
	(world["root"] as Node).free()
	controller.free()


## Ein Hindernis 8 m voraus auf derselben Spur ergibt die Lücke 8 m minus
## Fahrzeuglänge; das Traffic-Objekt enthält nur dieses eine Auto.
func test_obstacle_stops_car() -> void:
	var base := _base(SEED)
	var root := Node.new()
	var traffic := VehicleTraffic.new()
	root.add_child(traffic)
	traffic.spawn_lanes(1, base["graph"], base["controller"], base["rng"])
	assert_true(traffic.vehicles.size() == 1, "ein Auto erzeugt")
	var vehicle: Vehicle = traffic.vehicles[0]
	var p: Vector2 = vehicle.driver.position()
	var h: Vector2 = vehicle.driver.heading()
	var obstacle := Node3D.new()
	var ahead := Vector3(p.x + h.x * OBSTACLE_DIST, 0.0, p.y + h.y * OBSTACLE_DIST)
	obstacle.position = ahead
	traffic.obstacle = obstacle
	var expected: float = OBSTACLE_DIST - VehicleDriver.CAR_LENGTH
	assert_true(absf(traffic.lead_gap_of(vehicle) - expected) <= POSE_TOL, "Lücke zum Hindernis")
	root.free()
	obstacle.free()
	(base["controller"] as TrafficLightController).free()


## step() sammelt die Positionen vor dem Fortschritt, lead_gap_of() sammelt
## neu: weil alle drei Autos im Schritt dieselbe Strecke zurücklegen, bleibt
## die Lücke des mittleren Autos vor und nach dem Schritt gleich.
## Setzt [LaneDriver] von Hand: läuft mit den GDScript-Fahrern.
func test_step_uses_same_gap_as_lead_gap_of() -> void:
	LaneSim.enabled = false
	var base := _base(SEED)
	var root := Node.new()
	var traffic := VehicleTraffic.new()
	root.add_child(traffic)
	traffic.spawn_lanes(PAIR_COUNT, base["graph"], base["controller"], base["rng"])
	assert_true(traffic.vehicles.size() == PAIR_COUNT, "drei Autos erzeugt")
	var car: Vehicle = traffic.vehicles[0]
	var lead: Vehicle = traffic.vehicles[1]
	var behind: Vehicle = traffic.vehicles[2]
	var router: LaneRouter = base["graph"]
	var lane := _longest_lane(router.net)
	var starts := [OBSTACLE_DIST * 2.0, OBSTACLE_DIST * 3.0, OBSTACLE_DIST]
	var cars: Array[Vehicle] = [car, lead, behind]
	for k: int in cars.size():
		var d := cars[k].driver as LaneDriver
		d.setup_lane(router, d.traffic, d.rng, d.id, lane, starts[k])
		d.factor = DRIVE_SPEED / router.net.pieces[lane].speed
		d.cruise = DRIVE_SPEED
		d.speed = DRIVE_SPEED
	var gap: float = traffic.lead_gap_of(car)
	assert_true(gap > 0.0, "Lücke vor dem Schritt positiv")
	traffic.step(STEP)
	assert_almost_eq(
		traffic.lead_gap_of(car), gap, GAP_TOL, "gleiche Lücke vor und nach dem Schritt"
	)
	root.free()
	(base["controller"] as TrafficLightController).free()
	LaneSim.enabled = true


## Längste Spur des Netzes (drei Autos passen hintereinander).
func _longest_lane(net: LaneNet) -> int:
	var best := -1
	for i: int in net.lane_indices():
		if best < 0 or net.pieces[i].length > net.pieces[best].length:
			best = i
	return best


## Der Versatz zur Kamera, der alle Autos schlafen lässt (über 360 m).
const FAR_OFFSET := Vector3(0.0, 0.0, 500.0)
## Der Versatz zur Kamera, der Autos grob statt voll stuft (160..360 m).
const MID_OFFSET := Vector3(0.0, 0.0, 200.0)
## Toleranz für „bleibt stehen“ in m.
const STILL_TOL: float = 0.0001
## Framezahl für eine volle Durchrunde der groben Kurve.
const ROUND: int = 8


## Auch weit entfernte Autos bleiben sichtbar und fahren weiter (grob).
func test_far_cars_stay_visible_and_drive() -> void:
	var world := _world(SEED)
	var traffic: VehicleTraffic = world["traffic"]
	var starts: Array[Vector3] = []
	for vehicle: Vehicle in traffic.vehicles:
		starts.append(vehicle.position)
	traffic._apply_activity(traffic.vehicles[0].global_position + FAR_OFFSET)
	for i: int in traffic.vehicles.size():
		assert_true(traffic.vehicles[i].visible, "fern bleibt sichtbar")
		assert_eq(traffic._levels[i], ActivityLevel.COARSE, "fern rechnet grob")
		var body: MeshInstance3D = traffic.vehicles[i].body
		assert_true(body.visibility_range_end >= 800.0, "Sichtweite reicht über die Straßen")
	for _tick: int in ROUND:
		traffic.step(STEP)
	var moved := 0
	for i: int in traffic.vehicles.size():
		moved += int(traffic.vehicles[i].position.distance_to(starts[i]) > STILL_TOL)
	assert_true(moved > 0, "ferne Autos fahren weiter")
	(world["root"] as Node).free()
	(world["controller"] as TrafficLightController).free()


## Grobe Autos bleiben sichtbar und fahren nur jeder 4. Frame weiter.
func test_activity_coarse_skips_the_other_frames() -> void:
	var world := _world(SEED)
	var traffic: VehicleTraffic = world["traffic"]
	traffic._apply_activity(traffic.vehicles[0].global_position + MID_OFFSET)
	assert_eq(traffic._levels[0], ActivityLevel.COARSE, "200 m stuft grob")
	assert_true(traffic.vehicles[0].visible, "Grobe bleibt sichtbar")
	traffic.step(STEP)
	var after_first := traffic.vehicles[0].position
	for _tick: int in ActivityLevel.COARSE_EVERY - 1:
		traffic.step(STEP)
	assert_true(
		traffic.vehicles[0].position.distance_to(after_first) <= STILL_TOL,
		"Die Frames nach dem Tick bringen nichts"
	)
	(world["root"] as Node).free()
	(world["controller"] as TrafficLightController).free()

## Zusammenfassung: geprüft sind Zielanzahl, Erzeugung, Spawn-Abstand, Pose,
## Bewegung mit Abstand, die Lücke gegen ein Hindernis und die Frame-Lücke;
## dazu die Aktivitätsstufen.
