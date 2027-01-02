extends "res://tests/test_case.gd"
## Tests rund um graph (zusammengelegt aus 3 Dateien).

# --- graph_heights -------------------------------------------------
# Update the heights of a street graph instead of rebuilding.


func _poly(a: Vector3, b: Vector3, c: Vector3) -> StreetPlanData.Poly:
	var p := StreetPlanData.Poly.new()
	p.cls = 2
	p.name = "T"
	p.points = [a, b, c]
	return p


func test_patched_graph_keeps_shape_and_takes_new_heights() -> void:
	var plan := StreetPlanData.new()
	plan.roads = [
		_poly(Vector3(-100, 0, 0), Vector3(0, 0, 0), Vector3(100, 0, 0)),
		_poly(Vector3(0, 0, -100), Vector3(0, 0, 0), Vector3(0, 0, 100)),
	]
	var graph := StreetGraph.build(plan)
	var lifted := StreetPlanData.new()
	lifted.roads = [
		_poly(Vector3(-100, 2, 0), Vector3(0, 5, 0), Vector3(100, 8, 0)),
		_poly(Vector3(0, 2, -100), Vector3(0, 5, 0), Vector3(0, 8, 100)),
	]
	var out := GraphHeights.patched(graph, lifted)
	assert_eq(out.nodes.size(), graph.nodes.size(), "gleiche Knoten")
	assert_eq(out.edges.size(), graph.edges.size(), "gleiche Kanten")
	var top := 0.0
	for n: Vector3 in out.nodes:
		if absf(n.x) < 1.0 and absf(n.z) < 1.0:
			top = n.y
	assert_true(absf(top - 5.0) < 0.1, "Kreuzung auf neuer Höhe: %f" % top)
	for e: StreetGraph.Edge in out.edges:
		assert_eq(e.points[0], out.nodes[e.a], "Kantenende = Knoten")
	assert_eq(graph.nodes[0].y, 0.0, "Original unverändert")
	assert_true(GraphHeights.patched(null, lifted) == null, "null bleibt null")


# --- graph_sidewalks -----------------------------------------------
# Sidewalk graph of the city, zebras as crossings.


func _walks() -> GraphSidewalks:
	var graph := TestRealCity.graph()
	return GraphSidewalks.build(graph, GraphTrafficLayout.build(graph, TestRealCity.plan()))


## Enough nodes, each has neighbors; crossings cross the roadway.
func test_nodes_and_crossings() -> void:
	var w := _walks()
	assert_true(w.graph.nodes.size() > 1000, "Zu wenige Gehwegknoten")
	assert_true(w.crosswalks.size() > 100, "Zu wenige Überwege")
	for i: int in w.graph.nodes.size():
		assert_false((w.graph.neighbors[i] as Array).is_empty(), "Knoten %d isoliert" % i)
	for k: int in w.crosswalks.size():
		var cw := w.crosswalks[k]
		assert_true(cw.area.size.length() > 6.0, "Überweg %d zu kurz" % k)


## Lonely nodes go, links and crossings keep pointing at the same places.
func test_lonely_nodes_are_dropped() -> void:
	var g := SidewalkGraph.new()
	for x: int in 5:
		g.add_node(Vector2(x, 0.0), float(x), 1.0)
	g.connect_nodes(1, 2)
	g.set_crossing(2, 4, 7)
	g.drop_lonely()
	assert_eq(g.nodes, [Vector2(1, 0), Vector2(2, 0), Vector2(4, 0)] as Array[Vector2])
	assert_eq(g.neighbors[1], [0, 2] as Array[int])
	assert_eq(g.heights, PackedFloat32Array([1.0, 2.0, 4.0]))
	assert_eq(g.crossing_between(1, 2), 7)
	assert_eq(g.crossing_between(0, 1), -1)


## The largest connected part covers more than half of the nodes.
func test_mostly_connected() -> void:
	var w := _walks()
	var seen := PackedByteArray()
	seen.resize(w.graph.nodes.size())
	var best := 0
	for start: int in w.graph.nodes.size():
		if seen[start] == 1:
			continue
		var size := 0
		var stack: Array[int] = [start]
		seen[start] = 1
		while not stack.is_empty():
			var n: int = stack.pop_back()
			size += 1
			for m: int in w.graph.neighbors[n]:
				if seen[m] == 0:
					seen[m] = 1
					stack.append(m)
		best = maxi(best, size)
	assert_true(best > w.graph.nodes.size() / 2, "Größter Teil nur %d" % best)


## Cars know the crossings at their traffic light lanes.
func test_lanes_know_crosswalks() -> void:
	var graph := TestRealCity.graph()
	var layout := GraphTrafficLayout.build(graph, TestRealCity.plan())
	var w := GraphSidewalks.build(graph, layout)
	var net := LaneNet.build(graph, TestRealCity.plan(), layout, w.crossings)
	var with_cw := 0
	for i: int in net.lane_indices():
		with_cw += 1 if net.pieces[i].cw_in >= 0 else 0
	assert_true(with_cw > 100, "Nur %d Spuren mit Überweg" % with_cw)


# --- graph_street_props --------------------------------------------
# Lamps, traffic lights, furniture and signs on the street graph.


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


## Near the camera pole and glass draw exactly the near model, not the far part as well.
func test_lamp_pole_without_far_part() -> void:
	for kind: int in StreetLampAssets.GLB_PATHS.size():
		var inst: Node3D = load(StreetLampAssets.GLB_PATHS[kind]).instantiate()
		var near := int(GlbMeta.extras(inst).get("dreiecke_nah", 0))
		inst.free()
		var drawn := 0
		for mesh: ArrayMesh in [
			StreetLampAssets.housing_mesh(kind), StreetLampAssets.glass_mesh(kind)
		]:
			for s: int in mesh.get_surface_count():
				drawn += MeshLods.triangles(mesh, s)
		assert_true(near > 0 and drawn <= near, "Art %d: %d statt %d" % [kind, drawn, near])


## The far rod of every lamp type stands inside the GLB shaft, not beside it.
func test_far_rod_inside_pole() -> void:
	for kind: int in StreetLampAssets.GLB_PATHS.size():
		var foot := StreetLampAssets.pole_foot(kind)
		var rod := StreetLampAssets.far_rod(kind).get_aabb()
		var rect := Rect2(rod.position.x, rod.position.z, rod.size.x, rod.size.z)
		assert_true(
			foot.has_area() and foot.encloses(rect),
			"Stab %d neben dem Mast: %s / %s" % [kind, rect, foot]
		)


## Lamps never stand in front of an entrance: they move along the sidewalk or drop out.
func test_lamps_clear_of_doors() -> void:
	var layout := LampLayout.new()
	layout.add(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), LampLayout.Kind.STANDARD)
	layout.add(Vector3(40.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), LampLayout.Kind.STANDARD)
	var doors := DoorClearance.new()
	doors.add_zone(Vector2(0.0, 0.5), Vector2(0.0, -1.0), 1.6)
	var out := GraphLampLayout.clear_of_doors(layout, doors)
	assert_eq(out.count(), 2)
	for p: Vector3 in out.positions:
		assert_false(doors.blocks(p, GraphLampLayout.DOOR_RADIUS), "Laterne vor Eingang: %s" % p)
	assert_eq(out.positions[1], Vector3(40.0, 0.0, 0.0))


## Card 566: a street crossing 2 m before the end of a 232 m stretch still makes a junction.
func test_crossing_close_to_the_end_of_a_long_street() -> void:
	var long: Array[Vector3] = [Vector3(0, 0, 0), Vector3(232, 0, 0)]
	var cross: Array[Vector3] = [Vector3(230, 0, -40), Vector3(230, 0, 40)]
	var out := GraphGeometry.split_polylines(
		[{"cls": 2, "points": long}, {"cls": 2, "points": cross}]
	)
	# end marks appear twice and leave pieces without length; only real pieces count
	var real := out.filter(
		func(e: Dictionary) -> bool: return e["points"][0].distance_to(e["points"][-1]) > 0.1
	)
	assert_eq(real.size(), 4, "both streets are cut at the crossing")
