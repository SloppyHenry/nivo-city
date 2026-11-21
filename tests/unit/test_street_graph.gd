extends "res://tests/test_case.gd"
## Tests für StreetGraph und GraphGeometry (S1.3): Schnitt, Knoten-Merging,
## Zusammenhang, Grade. Erst der Test, dann die Implementierung zählt.

const PLAN := "res://resources/city/street_plan.json"


## Der generierte Plan (ohne Handarbeit, die darf Sackgassen und lose Teile
## haben; das meldet die Prüfung): alle Car-Kanten in einer Komponente, keine
## Fußwege und keine Wohnstraßen/Gassen im Car-Graphen (D8).
func test_real_plan_car_edges_connected() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new(), false)
	var graph := StreetGraph.build(plan)
	assert_true(graph.edges.size() > 50, "Genug Kanten: %d" % graph.edges.size())
	for e: StreetGraph.Edge in graph.edges:
		assert_true(StreetGraph.GRAPH_CLASSES.has(e.cls), "Nur Graph-Klassen im Graphen")
	var seen := {}
	var queue: Array[int] = [0]
	seen[0] = true
	while not queue.is_empty():
		var n: int = queue.pop_back()
		for m: int in graph.neighbors(n):
			if not seen.has(m):
				seen[m] = true
				queue.append(m)
	assert_eq(seen.size(), graph.nodes.size(), "Alle Car-Knoten in einer Komponente")


## Broadway-Kreuzungen haben Grad 4 (keine Sechser an alten Rasterkreuzungen).
func test_broadway_crossings_have_degree_4() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	for n: int in graph.nodes.size():
		if not graph.node_classes[n].has(StreetGraph.Class.MAIN):
			continue
		var deg := graph.degree_of(n)
		# T (3) oder + (4): Stummel und Kurzkanten am Broadway entfallen per Regel.
		if deg > 2:
			assert_true(
				deg == 3 or deg == 4, "Broadway-Knoten Grad 3/4 bei %s" % str(graph.nodes[n])
			)


## Grad-1-Knoten liegen nur an Gates, Wendehämmern (Distanz < 2 m) oder am
## Stadtrand (Straßen enden außen am Rand, bis Anschlüsse kommen). Generierter
## Plan ohne Handarbeit: im Editor sind Sackgassen erlaubt.
func test_degree_1_only_at_gates_culs_or_edge() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new(), false)
	var graph := StreetGraph.build(plan)
	var anchors: Array[Vector2] = []
	for g: StreetPlanData.Point in plan.gates:
		anchors.append(Vector2(g.point.x, g.point.z))
	for c: StreetPlanData.Point in plan.cul_de_sacs:
		anchors.append(Vector2(c.point.x, c.point.z))
	var polys: Array = []
	for r: StreetPlanData.Poly in plan.roads:
		polys.append({"cls": r.cls, "points": r.points})
	anchors.append_array(StreetPlazas.rim_points(StreetPlazas.clip_roads(polys, plan), plan))
	var plazas: Array[Vector2] = []
	for pl: StreetPlanData.Plaza in plan.plazas:
		plazas.append(Vector2(pl.center.x, pl.center.z))
	var count := 0
	for n: int in graph.nodes.size():
		if graph.degree_of(n) != 1:
			continue
		count += 1
		var p := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		var near := false
		for a: Vector2 in anchors:
			if p.distance_to(a) < 2.0:
				near = true
		var at_plaza := false
		for a: Vector2 in plazas:
			if p.distance_to(a) < 25.0:
				at_plaza = true
		var at_edge := absf(p.x) >= plan.half_extent - 3.0 or absf(p.y) >= plan.half_extent - 3.0
		assert_true(
			near or at_edge or at_plaza, "Grad-1 nur an Gate/Wendehammer/Rand/Platz: %s" % str(p)
		)
	assert_true(count > 0, "Es gibt Endknoten")


## Flacher Plan: keine Steigungs-Verstöße in keiner Klasse.
func test_flat_plan_has_no_grade_violations() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	for cls: int in StreetGraph.Class.size():
		if cls == StreetGraph.Class.FOOTPATH:
			continue
		assert_eq(graph.grade_violations(cls).size(), 0, "Keine Verstöße in Klasse %d" % cls)


## Synthetisch: zwei kreuzende Linien ergeben 4 Kanten und einen Grad-4-Knoten.
func test_crossing_splits_into_four_edges() -> void:
	var graph := (
		StreetGraph
		. build_from_polys(
			[
				{
					"cls": StreetGraph.Class.GRID,
					"points": [Vector3(-100, 0, 0), Vector3(100, 0, 0)]
				},
				{
					"cls": StreetGraph.Class.MAIN,
					"points": [Vector3(0, 0, -100), Vector3(0, 0, 100)]
				},
			]
		)
	)
	assert_eq(graph.edges.size(), 4, "Vier Kanten nach dem Schnitt")
	assert_eq(graph.nodes.size(), 5, "Mitte + vier Enden")
	var mid := -1
	for n: int in graph.nodes.size():
		if graph.nodes[n].length() < 1.0:
			mid = n
	assert_true(mid >= 0, "Mittlerer Knoten gefunden")
	assert_eq(graph.degree_of(mid), 4, "Kreuzung hat Grad 4")
	assert_eq(graph.edges_of(StreetGraph.Class.MAIN).size(), 2, "Zwei MAIN-Kanten")
	var e := graph.nearest_edge(Vector2(50.0, 0.4))
	assert_eq(graph.edges[e].cls, StreetGraph.Class.GRID, "nearest_edge findet GRID")


## Knoten-Merging: zwei Enden 0,5 m auseinander landen auf einem Knoten.
func test_close_endpoints_merge() -> void:
	var graph := (
		StreetGraph
		. build_from_polys(
			[
				{"cls": StreetGraph.Class.GRID, "points": [Vector3(0, 0, 0), Vector3(0, 0, 100)]},
				{
					"cls": StreetGraph.Class.GRID,
					"points": [Vector3(0.5, 0, 100), Vector3(0.5, 0, 200)]
				},
			]
		)
	)
	assert_eq(graph.nodes.size(), 3, "Nahes Ende gemerged")
	assert_eq(graph.degree_of(1), 2, "Mittlerer Knoten Grad 2")


## Rampe: 7 m über 100 m verletzt MAIN (6 %), GRID (8 %) mit 4 m nicht; alle
## Kantenarme eines Knotens teilen dessen y.
func test_ramp_grade_violations_and_shared_node_y() -> void:
	var graph := (
		StreetGraph
		. build_from_polys(
			[
				{"cls": StreetGraph.Class.MAIN, "points": [Vector3(0, 0, 0), Vector3(100, 7, 0)]},
				{"cls": StreetGraph.Class.GRID, "points": [Vector3(0, 0, 50), Vector3(100, 4, 50)]},
				{
					"cls": StreetGraph.Class.GRID,
					"points": [Vector3(50, 0, -50), Vector3(50, 3.5, 0)]
				},
			]
		)
	)
	# Beide MAIN-Arme der Rampe (sie wird an der querenden GRID geteilt) sind 7 %
	assert_eq(graph.grade_violations(StreetGraph.Class.MAIN).size(), 2, "Beide MAIN-Arme verstoßen")
	assert_eq(graph.grade_violations(StreetGraph.Class.GRID).size(), 0, "GRID-Rampe ok (4 % < 8 %)")
	# Knoten in der Mitte: beide GRID-Arme und der MAIN-Arm teilen sein y
	var mid := -1
	for n: int in graph.nodes.size():
		if absf(graph.nodes[n].x - 50.0) < 1.0 and absf(graph.nodes[n].z) < 1.0:
			mid = n
	assert_true(mid >= 0, "Mittlerer Knoten da")
	for e: StreetGraph.Edge in graph.edges:
		if e.a == mid or e.b == mid:
			var end: Vector3 = e.points[0] if e.a == mid else e.points[e.points.size() - 1]
			assert_eq(end.y, graph.nodes[mid].y, "Kantenarm teilt die Knoten-Höhe")
