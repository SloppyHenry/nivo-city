extends "res://tests/test_case.gd"
## Tests für CitizenSpawner: Personen werden erzeugt und laufen über den Graphen.

## Fester Simulationsschritt in Sekunden.
const STEP: float = 0.1
## Anzahl der Bürger:innen pro Test.
const COUNT: int = 12
## Simulationsdauer in Sekunden.
const SIM_SECONDS: float = 20.0
## Mindest-Strecke, die ein Bürger zurücklegen muss.
const MOVE_MIN: float = 1.0
## Toleranz für die Blickrichtung in rad.
const HEADING_TOL: float = 0.5
## Toleranz für die Bodenhöhe wegen float32-Rundung in Vector3.
const GROUND_TOL: float = 0.001
## Seed für alle Tests.
const SEED: int = 7
## Bürgeranzahl für den Begleitungs-Test.
const FOLLOW_COUNT: int = 30
## Maximale Distanz einer Begleitung zur Anführer:in in m (xz-Ebene).
const FOLLOW_MAX: float = 1.0
## Untergrenze der vom Graph gesetzten Gehweghöhe in m.
const GRAPH_Y_MIN: float = 0.1
## Toleranz für die Gehweghöhe der Bürger:innen in m.
const GRAPH_Y_TOL: float = 0.0001


## Welt aus Netz, Graph, Ampel und Zufall mit festem Seed.
func _world() -> Dictionary:
	var config := CityConfig.new()
	var network := RoadNetwork.build(config)
	var graph := SidewalkGraph.build(network)
	var controller := TrafficLightController.new()
	controller.timing = TrafficTiming.new()
	controller.setup(network)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	return {
		"graph": graph,
		"controller": controller,
		"rng": rng,
		"sidewalk_y": config.curb_height,
	}


## Die Zielanzahl folgt der Dichte und wird nach oben begrenzt.
func test_target_count() -> void:
	assert_eq(CitizenSpawner.target_count(60, 1.0), 60, "volle Dichte")
	assert_eq(CitizenSpawner.target_count(60, 0.5), 30, "halbe Dichte")
	assert_eq(CitizenSpawner.target_count(60, 0.25), 15, "viertel Dichte")
	assert_eq(CitizenSpawner.target_count(60, 2.0), 60, "Dichte über 1")


## Der Spawner hängt genau [count] Bürger ein, jeder mit Körper-Kind.
func test_spawn_creates_citizens() -> void:
	var world := _world()
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, world["graph"], world["controller"], world["rng"])
	assert_eq(spawner.get_child_count(), COUNT, "12 Bürger eingehängt")
	assert_eq(spawner.citizens.size(), COUNT, "12 Bürger im Array")
	for citizen: Citizen in spawner.citizens:
		assert_true(citizen.body != null, "Bürger hat ein Körper-Kind")
	root.free()
	(world["controller"] as TrafficLightController).free()


## Die Gehweghöhe kommt aus dem Graph; alle Bürger:innen nutzen dieselbe Höhe.
func test_sidewalk_y_from_graph() -> void:
	var world := _world()
	var graph: SidewalkGraph = world["graph"]
	assert_true(graph.sidewalk_y >= GRAPH_Y_MIN, "Graph-Höhe fehlt")
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, graph, controller, world["rng"])
	for citizen: Citizen in spawner.citizens:
		assert_almost_eq(citizen.sidewalk_y, graph.sidewalk_y, GRAPH_Y_TOL, "Höhe folgt dem Graph")
	root.free()
	controller.free()


## Nach 20 s läuft mindestens ein Bürger über 1 m; die Höhe bleibt immer
## zwischen Straße und Gehweg.
func test_citizens_move_and_stay_grounded() -> void:
	var world := _world()
	var sidewalk_y: float = world["sidewalk_y"]
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, world["graph"], controller, world["rng"])
	var starts: Array[Vector3] = []
	for citizen: Citizen in spawner.citizens:
		starts.append(citizen.position)
	var moved_any: bool = false
	for _step: int in int(SIM_SECONDS / STEP):
		controller.tick(STEP)
		for i: int in spawner.citizens.size():
			var citizen: Citizen = spawner.citizens[i]
			citizen.advance(STEP)
			assert_true(
				(
					citizen.position.y >= 0.0 - GROUND_TOL
					and citizen.position.y <= sidewalk_y + GROUND_TOL
				),
				"Höhe zwischen 0 und Gehweg"
			)
			if starts[i].distance_to(citizen.position) > MOVE_MIN:
				moved_any = true
	assert_true(moved_any, "Mindestens ein Bürger lief über 1 m")
	root.free()
	controller.free()


## Ein laufender Bürger blickt nach der Simulation in seine Heading-Richtung.
func test_citizen_faces_heading() -> void:
	var world := _world()
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, world["graph"], controller, world["rng"])
	for _step: int in int(SIM_SECONDS / STEP):
		controller.tick(STEP)
		for citizen: Citizen in spawner.citizens:
			citizen.advance(STEP)
	var facing: int = -1
	for i: int in spawner.citizens.size():
		if spawner.citizens[i].brain.moving:
			facing = i
			break
	assert_true(facing >= 0, "Es läuft mindestens ein Bürger")
	if facing >= 0:
		var citizen: Citizen = spawner.citizens[facing]
		var ziel: float = atan2(citizen.brain.heading.x, citizen.brain.heading.y)
		assert_true(
			angle_difference(citizen.rotation.y, ziel) <= HEADING_TOL, "Blick folgt dem Heading"
		)
	root.free()
	controller.free()


## Begleitungen bleiben nach 10 s Simulation höchstens 1 m von ihrer
## Anführer:in entfernt (xz-Ebene).
func test_followers_stay_beside_leader() -> void:
	var world := _world()
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(FOLLOW_COUNT, world["graph"], controller, world["rng"])
	var steps := int(10.0 / STEP)
	for _step: int in steps:
		controller.tick(STEP)
		for citizen: Citizen in spawner.citizens:
			citizen.advance(STEP)
	var followers: int = 0
	for citizen: Citizen in spawner.citizens:
		if citizen.leader == null:
			continue
		followers += 1
		var dx: float = citizen.brain.position.x - citizen.leader.brain.position.x
		var dy: float = citizen.brain.position.y - citizen.leader.brain.position.y
		assert_true(Vector2(dx, dy).length() <= FOLLOW_MAX, "Begleitung nahe Anführer:in")
	assert_true(followers > 0, "Es gibt mindestens eine Begleitung")
	root.free()
	controller.free()


## Auf der Zone-Karte starten alle Bürger:innen auf Gehwegen der Siedlungsgebiete.
func test_starts_only_in_settlement() -> void:
	var cfg := CityConfig.new()
	cfg.grid_count = 17
	cfg.half_extent = 452.0
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var net := RoadNetwork.build(cfg, ZonePlanner.plan(cfg, rng))
	var controller := TrafficLightController.new()
	controller.timing = TrafficTiming.new()
	controller.setup(net)
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, SidewalkGraph.build(net), controller, rng)
	assert_true(net.zones.cells_of_zone(ZoneMap.Zone.SUBURB).size() > 0, "Die Karte hat Vorstadt.")
	for citizen: Citizen in spawner.citizens:
		assert_true(net.settlement_at(citizen.brain.position), "Start auf dem Land.")
	root.free()
	controller.free()


## Der Versatz zur Kamera, der alle Bürger:innen schlafen lässt (über 360 m).
const FAR_OFFSET := Vector3(0.0, 0.0, 500.0)
## Der Versatz zur Kamera, der Bürger:innen grob statt voll stuft (160..360 m).
const MID_OFFSET := Vector3(0.0, 0.0, 200.0)
## Toleranz für „bleibt stehen“ in m.
const STILL_TOL: float = 0.0001
## Framezahl für eine volle Durchrunde der groben Kurve.
const ROUND: int = 8


## Schlafende Bürger:innen sind unsichtbar, laufen nicht mehr und bleiben stehen.
func test_activity_sleep_stops_and_hides() -> void:
	var world := _world()
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, world["graph"], controller, world["rng"])
	var starts: Array[Vector3] = []
	for citizen: Citizen in spawner.citizens:
		starts.append(citizen.global_position)
	spawner._apply_activity(spawner.citizens[0].global_position + FAR_OFFSET)
	for i: int in spawner.citizens.size():
		assert_false(spawner.citizens[i].visible, "Schlafende ist unsichtbar")
		assert_eq(
			spawner.citizens[i].process_mode, Node.PROCESS_MODE_DISABLED, "Schlafende läuft nicht"
		)
	for _tick: int in ROUND:
		spawner._process(STEP)
	for i: int in spawner.citizens.size():
		assert_true(
			spawner.citizens[i].global_position.distance_to(starts[i]) <= STILL_TOL,
			"Schlafende bleibt stehen"
		)
	root.free()
	controller.free()


## Grobe Bürger:innen bleiben sichtbar und arbeiten nur jeder 4. Frame weiter.
func test_activity_coarse_skips_the_other_frames() -> void:
	var world := _world()
	var controller: TrafficLightController = world["controller"]
	var root := Node.new()
	var spawner := CitizenSpawner.new()
	root.add_child(spawner)
	spawner.spawn(COUNT, world["graph"], controller, world["rng"])
	spawner._apply_activity(spawner.citizens[0].global_position + MID_OFFSET)
	assert_eq(spawner._levels[0], ActivityLevel.COARSE, "200 m stuft grob")
	assert_true(spawner.citizens[0].visible, "Grobe bleibt sichtbar")
	assert_eq(spawner.citizens[0].process_mode, Node.PROCESS_MODE_DISABLED, "Grobe Framezeit aus")
	spawner._process(STEP)
	var after_first: Vector3 = spawner.citizens[0].global_position
	for _tick: int in ActivityLevel.COARSE_EVERY - 1:
		spawner._process(STEP)
	assert_true(
		spawner.citizens[0].global_position.distance_to(after_first) <= STILL_TOL,
		"Die Frames nach dem Tick bringen nichts"
	)
	root.free()
	controller.free()

## Zusammenfassung: geprüft sind Zielanzahl, Erzeugung, Bewegung mit
## Bodenhöhe, Blickrichtung und Begleitungsabstand; dazu die Aktivitätsstufen.
