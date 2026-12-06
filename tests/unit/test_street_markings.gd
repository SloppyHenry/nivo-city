extends "res://tests/test_case.gd"
## Tests for StreetMarkings: markings never leave the asphalt
## (vertex sampling), class rules, stop lines only at signalized nodes.

const PLAN := "res://resources/city/street_plan.json"


func _poly(cls: int, a: Vector3, b: Vector3) -> Dictionary:
	return {"cls": cls, "points": [a, b]}


## Every marking vertex lies within the half width of an edge.
func test_markings_stay_on_asphalt() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var m := StreetMarkings.build(graph, plan)
	var total := 0
	for surf: StreetMesher.Surface in [m.white, m.yellow, m.median]:
		for k in range(0, surf.verts.size(), 5):
			total += 1
			var v := surf.verts[k]
			var p := Vector2(v.x, v.z)
			var best := INF
			for e: StreetGraph.Edge in graph.edges:
				best = minf(
					best, StreetGraph.polyline_distance(p, e.points) - StreetGraph.road_half(e.cls)
				)
			assert_true(best <= 0.01, "Vertex %s ausserhalb des Asphalts (%.2f)" % [str(p), best])
	printerr("S2.2 tri_counts: ", m.tri_counts)
	assert_true(total > 500, "Markierungen vorhanden: %d" % total)
	assert_true(m.tri_counts["yellow"] > 0, "MAIN hat gelbe Linien")
	assert_true(m.tri_counts["median"] > 0, "BOULEVARD hat Mittelstreifen")


## Pure residential/grid-graph edge without a junction: dashed center line, no stop line.
func test_grid_edge_dashed_no_crossing() -> void:
	var graph := StreetGraph.build_from_polys(
		[_poly(StreetGraph.Class.GRID, Vector3(0, 0, 0), Vector3(100, 0, 0))]
	)
	var m := StreetMarkings.build(graph, StreetPlanData.new())
	assert_eq(m.yellow.tris, 0)
	assert_true(m.white.tris > 0, "gestrichelte Mittellinie")
	for v: Vector3 in m.white.verts:
		assert_true(absf(v.z) < 0.1, "nur Mittellinie: z=%.2f" % v.z)


## T-junction with MAIN: stop lines/zebra on the entry side; two GRID: none.
func test_signalled_junction_gets_stop_lines() -> void:
	var main := StreetGraph.Class.MAIN
	var t_main := (
		StreetGraph
		. build_from_polys(
			[
				_poly(main, Vector3(-100, 0, 0), Vector3(0, 0, 0)),
				_poly(main, Vector3(0, 0, 0), Vector3(100, 0, 0)),
				_poly(StreetGraph.Class.GRID, Vector3(0, 0, 0), Vector3(0, 0, 100)),
			]
		)
	)
	var with_signal := StreetMarkings.build(t_main, StreetPlanData.new())
	var grid := StreetGraph.Class.GRID
	var t_grid := (
		StreetGraph
		. build_from_polys(
			[
				_poly(grid, Vector3(-100, 0, 0), Vector3(0, 0, 0)),
				_poly(grid, Vector3(0, 0, 0), Vector3(100, 0, 0)),
				_poly(grid, Vector3(0, 0, 0), Vector3(0, 0, 100)),
			]
		)
	)
	var without := StreetMarkings.build(t_grid, StreetPlanData.new())
	var n_with := _count_near(with_signal.white, Vector2.ZERO, 20.0, 8.0)
	var n_without := _count_near(without.white, Vector2.ZERO, 20.0, 8.0)
	assert_true(n_with > n_without, "Zebra/Haltelinie nur am signalisierten Knoten")


## Vertices within radius [r] around [c] that don't lie on the center line (|z|<0.2).
func _count_near(surf: StreetMesher.Surface, c: Vector2, r: float, _min_off: float) -> int:
	var n := 0
	for v: Vector3 in surf.verts:
		var p := Vector2(v.x, v.z)
		if p.distance_to(c) <= r and absf(v.z) > 0.2 and absf(v.x) > 0.2:
			n += 1
	return n
