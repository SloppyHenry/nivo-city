extends "res://tests/test_case.gd"
## Tests für StreetPlazas (S2.3): Pflaster deckt keine weiterlaufende Kante,
## GRID-Gassen enden am Rand der Broadway-Ellipsen, sieben Plätze gepflastert.

const PLAN := "res://resources/city/street_plan.json"


func test_paved_never_covers_car_edges() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var pset := StreetPlazas.build(graph, plan)
	printerr("S2.3 tri_counts: ", pset.tri_counts)
	# 99 seit den Knick-Knoten (2026-11-21, runder Platz 4 Dreiecke weniger).
	assert_true(pset.paved.tris > 90, "Pflaster vorhanden: %d" % pset.paved.tris)
	var v := pset.paved.verts
	var idx := pset.paved.indices
	for t in range(0, idx.size(), 3):
		var a := Vector2(v[idx[t]].x, v[idx[t]].z)
		var b := Vector2(v[idx[t + 1]].x, v[idx[t + 1]].z)
		var c := Vector2(v[idx[t + 2]].x, v[idx[t + 2]].z)
		for p: Vector2 in [(a + b + c) / 3.0, (a + b) * 0.5, (b + c) * 0.5, (c + a) * 0.5]:
			for e: StreetGraph.Edge in graph.edges:
				assert_true(
					_lateral(p, e) >= StreetGraph.road_half(e.cls) - 0.05,
					"Pflaster auf Fahrbahn bei %s" % str(p)
				)


func test_grid_ends_at_broadway_plaza() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	for p: StreetPlanData.Plaza in plan.plazas:
		if p.kind != "bw":
			continue
		for e: StreetGraph.Edge in graph.edges:
			if e.cls != StreetGraph.Class.GRID:
				continue
			for pt: Vector3 in e.points:
				assert_false(
					StreetPlazas.in_ellipse(p, Vector2(pt.x, pt.z), 0.98),
					"GRID-Punkt %s in %s" % [str(pt), p.name]
				)


func test_clip_roads_splits_polyline() -> void:
	var plan := StreetPlanData.new()
	var pl := StreetPlanData.Plaza.new()
	pl.kind = "bw"
	pl.rx = 10.0
	pl.ry = 5.0
	plan.plazas.append(pl)
	var polys := [
		{
			"cls": StreetGraph.Class.GRID,
			"points": [Vector3(-30, 0, 0), Vector3(30, 0, 0)] as Array[Vector3]
		}
	]
	var out := StreetPlazas.clip_roads(polys, plan)
	assert_eq(out.size(), 2, "zwei Stuecke")
	assert_true(absf(out[0]["points"][1].x + 10.0) < 0.01, "endet bei -10")
	assert_true(absf(out[1]["points"][0].x - 10.0) < 0.01, "beginnt bei 10")


## Querabstand zum Band der Kante; Punkte ausserhalb der Segmentlaenge zaehlen als weit weg.
func _lateral(p: Vector2, e: StreetGraph.Edge) -> float:
	var best := INF
	for j in e.points.size() - 1:
		var a := Vector2(e.points[j].x, e.points[j].z)
		var seg := Vector2(e.points[j + 1].x, e.points[j + 1].z) - a
		var len2 := seg.length_squared()
		if len2 < 1e-9:
			continue
		var t := (p - a).dot(seg) / len2
		var eps := 0.05 / sqrt(len2)
		if t > eps and t < 1.0 - eps:
			best = minf(best, absf((p - a).cross(seg.normalized())))
	return best
