extends "res://tests/test_case.gd"
## Tests für das handgebaute Netz: Knick statt Kurve, gezeichnete Kurven bleiben,
## kein automatisches Verbinden, schlanke Prüfung ([StreetNetCheck]).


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


## Zwei Straßen als L: die Ecke bleibt ein Knoten (Knick), keine Kurve.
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


## Eine gezeichnete Kreisbahn bleibt (abseits der Kreuzungszuläufe) auf dem Kreis.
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


## Ein loses Ende 20 m neben einer Straße wird nicht automatisch verbunden.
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


## Ein Ende, das knapp vor einer Straße aufhört, rastet geradeaus ein.
func test_end_short_of_road_extends_to_it() -> void:
	var roads := _grid()
	roads.append([StreetGraph.Class.GRID, [Vector2(30, 120), Vector2(30, 66)]])
	var graph := StreetGraph.build(_plan(roads))
	var hit := false
	for n: int in graph.nodes.size():
		var p := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		hit = hit or (p.distance_to(Vector2(30, 60)) < 0.5 and graph.degree_of(n) == 3)
	assert_true(hit, "T-Knoten bei (30, 60)")


## Zwei parallele Straßen mit 8 m Mittenabstand: zu wenig Platz für Häuser.
func test_parallel_roads_too_close_flagged() -> void:
	var roads := _grid()
	roads.append([StreetGraph.Class.GRID, [Vector2(0, 80), Vector2(120, 80)]])
	var report := StreetChecker.check(_plan(roads))
	assert_true(_rules(report).has("bauplatz"), "bauplatz gemeldet: %s" % str(_rules(report)))


## Sauberes Raster: keine Meldung (60-m-Blöcke lassen genug Platz).
func test_clean_grid_has_no_findings() -> void:
	var report := StreetChecker.check(_plan(_grid()))
	assert_eq(report.total(), 0, report.text(5))


## Kurve, die tangential an einer Straße beginnt und leicht um sie pendelt
## (Zeichenstrich): eine Kante, keine Doppelkanten, bleibt auf dem Bogen.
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
