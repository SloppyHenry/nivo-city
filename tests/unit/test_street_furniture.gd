extends "res://tests/test_case.gd"
## Tests für StreetFurniturePlanner und StreetFurniture (A1.3).

## Anzahl der Stichproben für die Verbotszonen-Regel.
const SAMPLES: int = 500
## Toleranz beim Positionsvergleich.
const EPS: float = 0.001


## Großer Stadtnetz mit Zonenkarte, wie in den Laternen-Tests.
func _big_network() -> RoadNetwork:
	var cfg := CityConfig.new()
	cfg.grid_count = 17
	cfg.half_extent = 452.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return RoadNetwork.build(cfg, ZonePlanner.plan(cfg, rng))


## Die Planung ist deterministisch: gleicher Seed, gleiche Liste.
func test_plan_is_deterministic() -> void:
	var net := _big_network()
	var graph := SidewalkGraph.build(net)
	var lamps: Array[Vector3] = LampLayout.build(net).positions
	var lights: Array[Vector3] = TrafficLayout.build(net).vehicle_positions
	var a := StreetFurniturePlanner.plan(net, graph, lamps, lights, _rng(11))
	var b := StreetFurniturePlanner.plan(net, graph, lamps, lights, _rng(11))
	assert_eq(a.size(), b.size(), "Gleiche Anzahl bei gleichem Seed")
	for i: int in a.size():
		assert_eq(a[i].prop, b[i].prop, "Gleicher Typ %d" % i)
		assert_almost_eq(a[i].position.x, b[i].position.x, EPS, "Gleiche x %d" % i)
		assert_almost_eq(a[i].position.z, b[i].position.z, EPS, "Gleiche z %d" % i)


## Bei 500 Stichproben steht kein Möbel auf Fahrbahn oder Überweg.
func test_no_furniture_on_road_or_crosswalk() -> void:
	var net := _big_network()
	var graph := SidewalkGraph.build(net)
	var lamps: Array[Vector3] = LampLayout.build(net).positions
	var lights: Array[Vector3] = TrafficLayout.build(net).vehicle_positions
	var specs := StreetFurniturePlanner.plan(net, graph, lamps, lights, _rng(23))
	assert_true(specs.size() >= SAMPLES, "Mindestens %d Möbel geplant" % SAMPLES)
	var hw: float = net.config.road_half_width
	for i: int in SAMPLES:
		var p: Vector2 = Vector2(specs[i].position.x, specs[i].position.z)
		for x: float in net.road_lines_x:
			assert_true(absf(p.x - x) > hw, "Möbel %d nicht auf der Fahrbahn" % i)
		for z: float in net.road_lines_z:
			assert_true(absf(p.y - z) > hw, "Möbel %d nicht auf der Fahrbahn" % i)
		for cw: Rect2 in net.crosswalks:
			assert_false(cw.has_point(p), "Möbel %d nicht auf einem Überweg" % i)


## Kein Möbel steht näher als 3 m an einer Laterne oder Ampel.
func test_clear_of_lamps_and_lights() -> void:
	var net := _big_network()
	var graph := SidewalkGraph.build(net)
	var lamp_layout := LampLayout.build(net)
	var traffic := TrafficLayout.build(net)
	var lights: Array[Vector3] = []
	lights.append_array(traffic.vehicle_positions)
	lights.append_array(traffic.ped_positions)
	var specs := StreetFurniturePlanner.plan(net, graph, lamp_layout.positions, lights, _rng(31))
	var clear2: float = (
		StreetFurniturePlanner.LIGHT_CLEARANCE * StreetFurniturePlanner.LIGHT_CLEARANCE
	)
	for i: int in mini(SAMPLES, specs.size()):
		var p: Vector2 = Vector2(specs[i].position.x, specs[i].position.z)
		for lamp: Vector3 in lamp_layout.positions:
			assert_true(
				Vector2(lamp.x, lamp.z).distance_squared_to(p) >= clear2,
				"Möbel %d nicht an einer Laterne" % i
			)
		for light: Vector3 in lights:
			assert_true(
				Vector2(light.x, light.z).distance_squared_to(p) >= clear2,
				"Möbel %d nicht an einer Ampel" % i
			)


## In der Industrie stehen nur Hydrant und Poller.
func test_industry_only_hydrant_and_bollard() -> void:
	var net := _big_network()
	var graph := SidewalkGraph.build(net)
	var lamps: Array[Vector3] = LampLayout.build(net).positions
	var specs := StreetFurniturePlanner.plan(net, graph, lamps, [], _rng(5))
	var industry: int = 0
	for spec: StreetFurniturePlanner.FurnitureSpec in specs:
		var zone: int = net.zones.zone_at(Vector2(spec.position.x, spec.position.z))
		if zone != ZoneMap.Zone.INDUSTRY:
			continue
		industry += 1
		assert_true(
			spec.prop == "hydrant" or spec.prop == "poller",
			"Industrie nur Hydrant/Poller, fand %s" % spec.prop
		)
	assert_true(industry > 0, "Es gibt Möbel in der Industrie")


## Der Renderer baut je Typ einen Viertel-Batch-Knoten.
func test_renderer_builds_batches() -> void:
	var net := RoadNetwork.build(CityConfig.new())
	var graph := SidewalkGraph.build(net)
	var furniture := StreetFurniture.new()
	furniture.build(net, graph, LampLayout.build(net), TrafficLayout.build(net), _rng(3))
	assert_true(furniture.get_child_count() > 0, "Möbel-Batches vorhanden")
	for child: Node in furniture.get_children():
		assert_true(child.name.begins_with("Furn_"), "Batch heißt Furn_*")
		assert_true(child is QuarterBatchNode, "Batch ist ein QuarterBatchNode")
	furniture.queue_free()


## Ein frischer Zufallsgenerator mit Seed.
func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng
