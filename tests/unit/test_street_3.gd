extends "res://tests/test_case.gd"
## Tests rund um street (zusammengelegt aus 3 Dateien).

# --- street_levels -------------------------------------------------
# Levels: streets that cross in xz but lie one above the other
# (bridge) form no node and don't cut each other out.


func _cross(bridge_y: float) -> StreetGraph:
	var low := {
		"cls": StreetGraph.Class.HIGHWAY, "points": [Vector3(-100, 0, 0), Vector3(100, 0, 0)]
	}
	var high := {
		"cls": StreetGraph.Class.COLLECTOR,
		"points": [Vector3(0, bridge_y, -100), Vector3(0, bridge_y, 100)]
	}
	return StreetGraph.build_from_polys([low, high])


func test_same_level_makes_junction() -> void:
	var g := _cross(0.0)
	assert_eq(g.edges.size(), 4, "Kreuzung teilt beide Straßen")


func test_bridge_makes_no_junction() -> void:
	var g := _cross(8.0)
	assert_eq(g.edges.size(), 2, "Brücke: keine Teilung")
	assert_eq(g.nodes.size(), 4, "nur die Enden")


func test_bridge_does_not_cut_road_below() -> void:
	var g := _cross(8.0)
	var meshes := StreetMesher.build(g, StreetPlanData.new())
	var below := 0.0
	var above := 0.0
	for t: int in range(0, meshes.asphalt.indices.size(), 3):
		var a := meshes.asphalt.verts[meshes.asphalt.indices[t]]
		var b := meshes.asphalt.verts[meshes.asphalt.indices[t + 1]]
		var c := meshes.asphalt.verts[meshes.asphalt.indices[t + 2]]
		var area := absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) * 0.5
		if a.y < 4.0:
			below += area
		else:
			above += area
	assert_almost_eq(below, 200.0 * 24.0, 1.0, "Autobahn unter der Brücke vollständig")
	assert_almost_eq(above, 200.0 * 9.0, 1.0, "Brücke vollständig")


func test_bridge_gets_walls_and_pillars() -> void:
	var g := _cross(8.0)
	var b := BridgeMesher.build(g, GroundHeight.new())
	var deck: StreetMesher.Surface = b["deck"]
	var glow: StreetMesher.Surface = b["glow"]
	assert_true(deck.tris > 0, "Brückenwände")
	assert_true(glow.tris > 0, "Neonleiste")
	var low := 1e9
	for v: Vector3 in deck.verts:
		low = minf(low, v.y)
	assert_almost_eq(low, 0.0, 1e-4, "Pfeiler stehen auf dem Boden")


func test_ground_road_has_no_bridge() -> void:
	var b := BridgeMesher.build(_cross(0.0), GroundHeight.new())
	assert_eq((b["deck"] as StreetMesher.Surface).tris, 0)


# --- street_mesh_cache ---------------------------------------------
# StreetMeshCache: encoding and decoding the street surfaces.


func _surfaces() -> Dictionary:
	var out := {}
	for n: String in StreetMeshCache.NAMES:
		var s := StreetMesher.Surface.new()
		s.verts = PackedVector3Array([Vector3(1, 2, 3), Vector3(4, 5, 6), Vector3(7, 8, 9)])
		s.uvs = PackedVector2Array([Vector2.ZERO, Vector2.ONE, Vector2(0.5, 1)])
		s.indices = PackedInt32Array([0, 1, 2])
		s.tris = 1
		out[n] = s
	var g := StreetGraph.new()
	g.nodes = [Vector3.ZERO, Vector3(10, 1, 0)] as Array[Vector3]
	var e := StreetGraph.Edge.new()
	e.a = 0
	e.b = 1
	e.cls = 2
	e.points = [Vector3.ZERO, Vector3(5, 0.5, 1), Vector3(10, 1, 0)] as Array[Vector3]
	g.edges.append(e)
	g.node_classes = [PackedInt32Array([2]), PackedInt32Array([2])] as Array[PackedInt32Array]
	g.cul_nodes = {1: true}
	out["graph"] = g
	var l := LampLayout.new()
	l.add(Vector3(1, 0, 2), Vector3.RIGHT, LampLayout.Kind.DOUBLE)
	l.add(Vector3(3, 0, 4), Vector3.LEFT, LampLayout.Kind.OLD, Vector3(0.1, 0.2, 0.0))
	out["lamps"] = l
	return out


func test_roundtrip_keeps_surfaces() -> void:
	var back := StreetMeshCache._decode(StreetMeshCache._encode(_surfaces()))
	assert_eq(back.size(), StreetMeshCache.NAMES.size() + 2)
	var s: StreetMesher.Surface = back["curb"]
	assert_eq(s.verts[1], Vector3(4, 5, 6))
	assert_eq(s.indices.size(), 3)
	assert_eq(s.tris, 1)
	var g: StreetGraph = back["graph"]
	assert_eq(g.edges[0].points[1], Vector3(5, 0.5, 1))
	assert_eq(g.node_classes[1], PackedInt32Array([2]))
	assert_true(g.cul_nodes.has(1))
	var l: LampLayout = back["lamps"]
	assert_eq(l.kinds[1], LampLayout.Kind.OLD)
	assert_eq(l.lies[1], Vector3(0.1, 0.2, 0.0))
	assert_eq(l.colors[1], NeonPalette.LAMP_SOFT)


func test_broken_data_gives_empty() -> void:
	assert_true(StreetMeshCache._decode({}).is_empty())
	assert_true(StreetMeshCache._decode({"s": [1, 2]}).is_empty())


# --- street_net_check ----------------------------------------------
# Tests for the hand-built network: kink instead of curve, drawn curves stay,
# no automatic connecting, lean check ([StreetNetCheck]).


func _plan(roads: Array) -> StreetPlanData:
	var data := StreetPlanData.new()
	data.half_extent = 1000.0
	for r: Array in roads:
		var p := StreetPlanData.Poly.new()
		p.cls = int(r[0])
		for q: Vector2 in r[1]:
			p.points.append(Vector3(q.x, 0.0, q.y))
		data.roads.append(p)
	return data


func _grid() -> Array:
	var out: Array = []
	for i: int in 3:
		var c := float(i) * 60.0
		out.append([StreetGraph.Class.GRID, [Vector2(c, 0), Vector2(c, 120)]])
		out.append([StreetGraph.Class.GRID, [Vector2(0, c), Vector2(120, c)]])
	return out


func _rules(report: StreetReport) -> Array[String]:
	var out: Array[String] = []
	for v: Dictionary in report.violations:
		out.append(str(v["rule"]))
	return out


## Two streets as an L: the corner stays a node (kink), no curve.
func test_l_corner_stays_a_knick_node() -> void:
	var roads := _grid()
	roads.append([StreetGraph.Class.GRID, [Vector2(120, 0), Vector2(200, 0)]])
	roads.append([StreetGraph.Class.GRID, [Vector2(200, 0), Vector2(200, 60)]])
	var graph := StreetGraph.build(_plan(roads))
	var corner := -1
	for n: int in graph.nodes.size():
		if Vector2(graph.nodes[n].x, graph.nodes[n].z).distance_to(Vector2(200, 0)) < 0.5:
			corner = n
	assert_true(corner >= 0, "Eckknoten bei (200, 0) vorhanden")
	assert_eq(graph.degree_of(corner), 2, "Ecke mit zwei Armen")


## A drawn circular track stays on the circle (away from the junction approaches).
func test_drawn_curve_keeps_its_shape() -> void:
	var arc: Array[Vector2] = []
	for k: int in 31:
		var w := -PI * 0.5 + PI * 0.5 * float(k) / 30.0
		arc.append(Vector2(120, 60) + Vector2(cos(w), sin(w)) * 60.0)
	var roads := _grid()
	roads.append([StreetGraph.Class.GRID, arc])
	var graph := StreetGraph.build(_plan(roads))
	var worst := 0.0
	for e: StreetGraph.Edge in graph.edges:
		if e.points.size() < 10:
			continue
		for p: Vector3 in e.points:
			var d := absf(Vector2(p.x, p.z).distance_to(Vector2(120, 60)) - 60.0)
			worst = maxf(worst, d)
	assert_true(worst < 1.5, "Abweichung vom Kreis %.2f m" % worst)


## A loose end 20 m next to a street isn't connected automatically.
func test_loose_end_is_not_linked() -> void:
	var roads := _grid()
	roads.append([StreetGraph.Class.GRID, [Vector2(60, 60), Vector2(60, -20)]])
	roads.append([StreetGraph.Class.GRID, [Vector2(150, 20), Vector2(150, 100)]])
	var graph := StreetGraph.build(_plan(roads))
	var report := StreetChecker.check(_plan(roads))
	var found := false
	for e: StreetGraph.Edge in graph.edges:
		found = found or e.points[0].x > 140.0 or e.points[e.points.size() - 1].x > 140.0
	assert_true(found, "lose Straße bleibt im Graphen")
	assert_true(_rules(report).has("nicht_angebunden"), "Prüfung meldet sie")


## An end that stops just short of a street snaps in straight ahead.
func test_end_short_of_road_extends_to_it() -> void:
	var roads := _grid()
	roads.append([StreetGraph.Class.GRID, [Vector2(30, 120), Vector2(30, 66)]])
	var graph := StreetGraph.build(_plan(roads))
	var hit := false
	for n: int in graph.nodes.size():
		var p := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		hit = hit or (p.distance_to(Vector2(30, 60)) < 0.5 and graph.degree_of(n) == 3)
	assert_true(hit, "T-Knoten bei (30, 60)")


## Two parallel streets 8 m apart center to center: too little room for houses.
func test_parallel_roads_too_close_flagged() -> void:
	var roads := _grid()
	roads.append([StreetGraph.Class.GRID, [Vector2(0, 80), Vector2(120, 80)]])
	var report := StreetChecker.check(_plan(roads))
	assert_true(_rules(report).has("bauplatz"), "bauplatz gemeldet: %s" % str(_rules(report)))


## Clean grid: no message (60 m blocks leave enough room).
func test_clean_grid_has_no_findings() -> void:
	var report := StreetChecker.check(_plan(_grid()))
	assert_eq(report.total(), 0, report.text(5))


## Curve that starts tangentially at a street and wobbles slightly around it
## (drawn stroke): one edge, no double edges, stays on the arc.
func test_tangent_curve_stays_one_edge() -> void:
	var arc: Array[Vector2] = []
	for k: int in 31:
		var w := PI - PI * 0.5 * float(k) / 30.0
		var wobble := 0.08 * sin(float(k) * 2.0)
		arc.append(Vector2(120, 0) + Vector2(cos(w), sin(w)) * (60.0 + wobble))
	var roads := _grid()
	roads.append([StreetGraph.Class.GRID, arc])
	var graph := StreetGraph.build(_plan(roads))
	var pairs := {}
	var curve := 0
	for e: StreetGraph.Edge in graph.edges:
		var key := Vector2i(mini(e.a, e.b), maxi(e.a, e.b))
		assert_false(pairs.has(key), "Doppelkante %s" % key)
		pairs[key] = true
		if e.points.size() >= 10:
			curve += 1
	assert_eq(curve, 1, "Kurve als eine Kante")
