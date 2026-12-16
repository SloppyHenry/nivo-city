extends "res://tests/test_case.gd"
## Lamps, traffic lights, furniture and signs on the street graph.


## Enough lamps, and each stands next to (not on) its roadway.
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


## Every signalized junction has at least two vehicle lights; junctions with four
## arms switch two axes.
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


## Furniture keeps 3 m distance from lamps.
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


## Signs on the real city's buildings, normals horizontal.
func test_signs_on_buildings() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var specs := GraphSignPlanner.plan(TestRealCity.graph(), TestRealCity.placements(), rng)
	assert_true(specs.size() > 100, "Zu wenige Schilder: %d" % specs.size())
	for s: SignSpec in specs:
		assert_true(absf(s.normal.length() - 1.0) < 0.01 and absf(s.normal.y) < 0.01)


## Models with their own lettering ("_schrift" node) get no extra shop sign,
## otherwise two signs hang inside each other.
func test_no_shop_sign_over_own_lettering() -> void:
	assert_true(GraphSignPlanner.has_lettering("bahnhofsviertel/imbiss_zeile"))
	assert_false(GraphSignPlanner.has_lettering("hochhaeuser/mt_wohn"))
	assert_true(GraphSignPlanner.has_lettering("slums/container_2"), "_schrift_de/_en")
	assert_true(GraphSignPlanner.has_lettering("chinatown/wohnhaus_schilder"), "eigene Schilder")


## Buildings with their own signs get neither a shop sign nor vertical lettering.
func test_no_planned_signs_on_signed_models() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var signed: Array[GlbPlacement] = []
	for b: GlbPlacement in TestRealCity.placements():
		if BuildingMeta.lettering(b.group + "/" + b.model):
			signed.append(b)
	assert_true(signed.size() > 0)
	assert_eq(GraphSignPlanner.plan(TestRealCity.graph(), signed, rng).size(), 0)


## No two lamps of the real city stand closer than [constant GraphLampLayout.MIN_SPACING]
## (formerly two lamps right behind each other where spans met).
func test_lamps_keep_min_spacing() -> void:
	var layout := GraphLampLayout.build(TestRealCity.graph())
	var cells := {}
	var lim := GraphLampLayout.MIN_SPACING - 0.01
	for k: int in layout.count():
		var p := layout.positions[k]
		var c := Vector2i(floori(p.x / lim), floori(p.z / lim))
		for dx: int in [-1, 0, 1]:
			for dz: int in [-1, 0, 1]:
				for q: Vector3 in cells.get(c + Vector2i(dx, dz), []):
					var d := Vector2(p.x - q.x, p.z - q.z).length()
					assert_true(d >= lim, "Laternen %.1f m auseinander bei %s" % [d, p])
		if not cells.has(c):
			cells[c] = []
		(cells[c] as Array).append(p)


## The lamp pole mesh holds only the near model, not the shifted far copy.
func test_lamp_pole_without_far_part() -> void:
	var box := StreetLampAssets.housing_mesh(LampLayout.Kind.STANDARD).get_aabb()
	assert_true(box.position.z > -0.9, "Fernteil im Mast: %s" % box)


## The far rod of every lamp type stands inside the GLB shaft, not beside it.
func test_far_rod_inside_pole() -> void:
	for kind: int in StreetLampAssets.GLB_PATHS.size():
		var mesh := StreetLampAssets.housing_mesh(kind)
		var foot := StreetLampAssets.pole_foot(kind)
		var rod := StreetLamps._pole_stick(mesh, kind).get_aabb()
		var rect := Rect2(rod.position.x, rod.position.z, rod.size.x, rod.size.z)
		assert_true(
			foot.has_area() and foot.encloses(rect),
			"Stab %d neben dem Mast: %s / %s" % [kind, rect, foot]
		)
