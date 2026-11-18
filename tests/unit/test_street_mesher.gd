extends "res://tests/test_case.gd"
## Tests für StreetMesher (S2.1): keine Lücken/Überlappungen an 100
## gesampelten Kreuzungen (Punkt-Sampling), Dreieckzahl logged, Rampe: Band-y
## folgt dem Kanten-y (±1 cm), flacher Graph konstant.

const PLAN := "res://resources/city/street_plan.json"


## Reale Kreuzungen: Punkt-Sampling im Umkreis, jede Stelle einfach gedeckt.
func test_junctions_no_gaps_or_overlaps() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var meshes := StreetMesher.build(graph, plan)
	var junctions: Array[int] = []
	for n: int in graph.nodes.size():
		if graph.degree_of(n) >= 2:
			junctions.append(n)
	assert_true(junctions.size() >= 100, "Mindestens 100 Kreuzungen: %d" % junctions.size())
	# Isolierte Kreuzungen samplen: bei zwei Kreuzungen naeher als die Summe
	# ihrer Breiten ueberlappen die Huellen notwendig (siehe OFFENE_PUNKTE).
	var r_of := {}
	for n: int in junctions:
		var r := 0.0
		for i: int in graph.edges.size():
			var e := graph.edges[i]
			if e.a == n or e.b == n:
				r = maxf(r, StreetGraph.road_half(e.cls))
		r_of[n] = r
	var isolated: Array[int] = []
	for n: int in junctions:
		var ok := true
		for m: int in junctions:
			if m == n:
				continue
			var d := Vector2(graph.nodes[n].x, graph.nodes[n].z).distance_to(
				Vector2(graph.nodes[m].x, graph.nodes[m].z)
			)
			if d < r_of[n] + r_of[m] + 1.0:
				ok = false
				break
		if ok:
			isolated.append(n)
	assert_true(isolated.size() >= 100, "Mindestens 100 isolierte Kreuzungen: %d" % isolated.size())
	var cells := _tri_cells(meshes.asphalt)
	var jdata := StreetJunction.junction_data(graph)
	var sampled := 0
	for n: int in isolated:
		if sampled >= 100:
			break
		sampled += 1
		_check_junction(meshes, graph, n, cells, jdata)


## Dreieckzahlen werden geloggt und sind plausibel.
func test_triangle_count_logged() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var meshes := StreetMesher.build(graph, plan)
	printerr("S2.1 tri_counts: ", meshes.tri_counts)
	assert_true(meshes.tri_counts["asphalt"] > 500, "Asphalt-Dreiecke logged")
	assert_true(meshes.tri_counts["sidewalk"] > 500, "Gehweg-Dreiecke logged")


## Rampe: Ribbon-Vertex-y folgt dem Kanten-y (±1 cm).
func test_ramp_vertices_follow_edge_y() -> void:
	var polys := [{"cls": StreetGraph.Class.MAIN, "points": [Vector3(0, 0, 0), Vector3(100, 8, 0)]}]
	var graph := StreetGraph.build_from_polys(polys)
	var meshes := StreetMesher.build(graph, StreetPlanData.new())
	assert_true(meshes.asphalt.verts.size() > 0, "Band gebaut")
	for v: Vector3 in meshes.asphalt.verts:
		var t := clampf(v.x / 100.0, 0.0, 1.0)
		var expected := 8.0 * t + StreetMesher.Y_OFFSET
		assert_true(absf(v.y - expected) <= 0.01, "Vert-y %.3f erwartet %.3f" % [v.y, expected])


## Flacher Graph: alle Band-Vertex-y konstant = Y_OFFSET.
func test_flat_graph_constant_y() -> void:
	var polys := [{"cls": StreetGraph.Class.GRID, "points": [Vector3(0, 0, 0), Vector3(100, 0, 0)]}]
	var graph := StreetGraph.build_from_polys(polys)
	var meshes := StreetMesher.build(graph, StreetPlanData.new())
	for v: Vector3 in meshes.asphalt.verts:
		assert_true(absf(v.y - StreetMesher.Y_OFFSET) < 1e-6, "flach: y=%.4f" % v.y)


## Räumliches Hash: 10-m-Zelle -> Indizes der Asphalt-Dreiecke (je 3 Indizes).
func _tri_cells(surf: StreetMesher.Surface) -> Dictionary:
	var cells := {}
	var verts := surf.verts
	var idx := surf.indices
	for t in range(0, idx.size(), 3):
		var a := verts[idx[t]]
		var b := verts[idx[t + 1]]
		var c := verts[idx[t + 2]]
		var min_p := Vector2(a.x, a.z).min(Vector2(b.x, b.z)).min(Vector2(c.x, c.z))
		var max_p := Vector2(a.x, a.z).max(Vector2(b.x, b.z)).max(Vector2(c.x, c.z))
		for cx in range(int(floor(min_p.x / 10.0)), int(floor(max_p.x / 10.0)) + 1):
			for cy in range(int(floor(min_p.y / 10.0)), int(floor(max_p.y / 10.0)) + 1):
				var key := Vector2i(cx, cy)
				if not cells.has(key):
					cells[key] = []
				cells[key].append(t)
	return cells


## Prüft eine Kreuzung per Punkt-Sampling: Ist-Deckung == Soll-Deckung
## (Hülle ∪ Streifen der inzidenten Kanten), strikt einfach (keine Überlappung).
func _check_junction(
	meshes: StreetMesher.MeshSet, graph: StreetGraph, n: int, cells: Dictionary, jdata: Dictionary
) -> void:
	var r_max := 0.0
	var incident: Array[int] = []
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		if e.a == n or e.b == n:
			incident.append(i)
			r_max = maxf(r_max, StreetGraph.road_half(e.cls))
	var c := Vector2(graph.nodes[n].x, graph.nodes[n].z)
	var polys: Array = jdata.get(n, {}).get("polys", [])
	var verts := meshes.asphalt.verts
	var idx := meshes.asphalt.indices
	var r := int(ceil(r_max)) + 1
	for gx in range(-r, r + 1):
		for gy in range(-r, r + 1):
			var p := c + Vector2(gx + 0.37, gy + 0.53)
			if p.distance_to(c) > r_max + 0.5:
				continue
			var expected := _in_any(p, polys)
			if not expected:
				for i: int in incident:
					var e := graph.edges[i]
					# Echte Endtangente und Polylinie (gebogene Kanten), nicht die Sehne.
					var dir := StreetJunction.end_tangent(e, n, graph)
					var dist := StreetGraph.polyline_distance(p, e.points)
					var pull: float = jdata.get(n, {}).get("pull", {}).get(i, 0.0)
					# Der Streifen beginnt erst am Kreuzungsabzug; davor gilt das Polygon
					# (die Kreuzungsfläche folgt der Gehrung, nicht dem Rechteckende).
					if (
						(p - c).dot(dir) >= pull - 0.01
						and dist <= StreetGraph.road_half(e.cls) + 0.01
					):
						expected = true
						break
			var cover := 0
			var cover_strict := 0
			var seen := {}
			var kx := int(floor(p.x / 10.0))
			var ky := int(floor(p.y / 10.0))
			for cx in range(kx - 2, kx + 3):
				for cy in range(ky - 2, ky + 3):
					for t: int in cells.get(Vector2i(cx, cy), []):
						if seen.has(t):
							continue
						seen[t] = true
						var a := Vector2(verts[idx[t]].x, verts[idx[t]].z)
						var b := Vector2(verts[idx[t + 1]].x, verts[idx[t + 1]].z)
						var d := Vector2(verts[idx[t + 2]].x, verts[idx[t + 2]].z)
						if _in_tri(p, a, b, d):
							cover += 1
						if _in_tri_strict(p, a, b, d):
							cover_strict += 1
			assert_eq(cover >= 1, expected, "Deckung an Kreuzung %d bei %s" % [n, str(p)])
			assert_true(
				cover_strict <= 1,
				"Überlappung an Kreuzung %d bei %s (cover=%d)" % [n, str(p), cover_strict]
			)


## Liegt [p] in einem der Polygone?
static func _in_any(p: Vector2, polys: Array) -> bool:
	for poly: Variant in polys:
		if _in_poly(p, poly):
			return true
	return false


## Punkt-in-Polygon (Even-Odd, inkl. Rand egal).
static func _in_poly(p: Vector2, poly: PackedVector2Array) -> bool:
	var hit := false
	var j := poly.size() - 1
	for i in poly.size():
		var a := poly[i]
		var b := poly[j]
		if (a.y > p.y) != (b.y > p.y):
			var xc := a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x)
			if p.x < xc:
				hit = not hit
		j = i
	return hit


## Punkt-in-Dreieck (2D, inkl. Rand).
static func _in_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	return _in_tri_eps(p, a, b, c, 1e-9)


## Punkt-in-Dreieck (2D, strikt: Rand zählt nicht).
static func _in_tri_strict(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	return _in_tri_eps(p, a, b, c, -1e-9)


static func _in_tri_eps(p: Vector2, a: Vector2, b: Vector2, c: Vector2, eps: float) -> bool:
	var d1 := _sign(p, a, b)
	var d2 := _sign(p, b, c)
	var d3 := _sign(p, c, a)
	var has_neg := d1 < -eps or d2 < -eps or d3 < -eps
	var has_pos := d1 > eps or d2 > eps or d3 > eps
	return not (has_neg and has_pos)


static func _sign(p: Vector2, a: Vector2, b: Vector2) -> float:
	return (p.x - b.x) * (a.y - b.y) - (a.x - b.x) * (p.y - b.y)


## Windung: Quads und Dreiecke zeigen nach oben (Godot: Vorderseite im
## Uhrzeigersinn von oben, Rechte-Hand-Normale (b-a)x(c-a) zeigt nach -y),
## unabhängig von der Eingabereihenfolge.
func test_surface_faces_up() -> void:
	var s := StreetMesher.Surface.new()
	s.add_quad(Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(0, 0, 1))
	s.add_quad(Vector3(0, 0, 0), Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, 0))
	s.add_tri(Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1))
	s.add_tri(Vector3(0, 0, 0), Vector3(1, 0, 1), Vector3(1, 0, 0))
	for t in range(0, s.indices.size(), 3):
		var a := s.verts[s.indices[t]]
		var n := (s.verts[s.indices[t + 1]] - a).cross(s.verts[s.indices[t + 2]] - a)
		assert_true(n.y < 0.0, "Dreieck %d zeigt nach oben" % t)
