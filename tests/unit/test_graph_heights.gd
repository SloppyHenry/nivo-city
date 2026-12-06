extends "res://tests/test_case.gd"
## Update the heights of a street graph instead of rebuilding.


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
