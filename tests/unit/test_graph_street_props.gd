extends "res://tests/test_case.gd"
## E4 S3.1/S3.2: Laternen, Ampeln, Möbel und Schilder auf dem neuen Graphen.


## Genug Laternen, und jede steht neben (nicht auf) ihrer Fahrbahn.
func test_lamps_beside_roads() -> void:
	var graph := TestRealCity.graph()
	var layout := GraphLampLayout.build(graph)
	assert_true(layout.count() > 1000, "Zu wenige Laternen: %d" % layout.count())
	for k: int in range(0, layout.count(), 37):
		var p := Vector2(layout.positions[k].x, layout.positions[k].z)
		var i := graph.nearest_edge(p)
		var d := StreetGraph.polyline_distance(p, graph.edges[i].points)
		var half := StreetGraph.road_half(graph.edges[i].cls)
		assert_true(d > half, "Laterne %d auf der Fahrbahn (%.1f <= %.1f)" % [k, d, half])


## Jede Ampelkreuzung hat mindestens zwei Fahrzeugampeln; Kreuzungen mit vier
## Armen schalten zwei Achsen.
func test_traffic_lights_per_node() -> void:
	var graph := TestRealCity.graph()
	var layout := GraphTrafficLayout.build(graph, TestRealCity.plan())
	assert_true(layout.intersection_count > 50, "Zu wenige Ampelknoten.")
	var per := {}
	var axes := {}
	for k: int in layout.vehicle_count():
		var n: int = layout.vehicle_intersections[k]
		per[n] = int(per.get(n, 0)) + 1
		if not axes.has(n):
			axes[n] = {}
		(axes[n] as Dictionary)[layout.vehicle_axes[k]] = true
	for n: int in layout.intersection_count:
		assert_true(int(per.get(n, 0)) >= 2, "Kreuzung %d mit < 2 Ampeln" % n)
		if int(per.get(n, 0)) >= 4:
			assert_eq((axes[n] as Dictionary).size(), 2, "Kreuzung %d: eine Achse" % n)


## Möbel halten 3 m Abstand zu Laternen.
func test_furniture_clear_of_lamps() -> void:
	var graph := TestRealCity.graph()
	var lamps := GraphLampLayout.build(graph)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var specs := GraphFurniturePlanner.plan(graph, lamps.positions, rng)
	assert_true(specs.size() > 500, "Zu wenige Möbel.")
	for k: int in range(0, specs.size(), 53):
		var p := specs[k].position
		for q: Vector3 in lamps.positions:
			var d := Vector2(p.x - q.x, p.z - q.z).length()
			assert_true(d >= StreetFurniturePlanner.LIGHT_CLEARANCE - 0.01, "Möbel an Laterne")


## Schilder an den Gebäuden der echten Stadt, Normalen waagerecht.
func test_signs_on_buildings() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var specs := GraphSignPlanner.plan(TestRealCity.graph(), TestRealCity.placements(), rng)
	assert_true(specs.size() > 100, "Zu wenige Schilder: %d" % specs.size())
	for s: SignSpec in specs:
		assert_true(absf(s.normal.length() - 1.0) < 0.01 and absf(s.normal.y) < 0.01)
