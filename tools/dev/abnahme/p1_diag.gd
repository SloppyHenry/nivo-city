extends RefCounted


func run() -> void:
	var map := MapStore.load_map("res://resources/karten/neontal")
	var f := TerrainCodec.decode(map.terrain)
	var plan := MapPlan.to_plan(map, f)
	var follow := TerrainFollow.new()
	follow.set_field(f)
	follow.apply(plan)
	var lines: Array = []
	for r: StreetPlanData.Poly in plan.roads:
		if StreetGraph.GRAPH_CLASSES.has(r.cls):
			lines.append(r)
	var hits := 0
	for i: int in lines.size():
		for j: int in range(i + 1, lines.size()):
			hits += _cross(lines[i], lines[j])
	print("Q kreuzungen ohne knoten: ", hits)
	var g := StreetGraph.build(plan)
	var deg: Array[int] = []
	deg.resize(g.nodes.size())
	for e: StreetGraph.Edge in g.edges:
		deg[e.a] += 1
		deg[e.b] += 1
	var worst := 0.0
	var at := Vector3.ZERO
	for e: StreetGraph.Edge in g.edges:
		for k: int in 2:
			var n := e.a if k == 0 else e.b
			if deg[n] < 3:
				continue
			var pts := e.points.duplicate()
			if k == 1:
				pts.reverse()
			var y := P1Junctions._y_at(pts, 8.0)
			if absf(y - g.nodes[n].y) > worst:
				worst = absf(y - g.nodes[n].y)
				at = g.nodes[n]
	print("Q schlimmster knoten ", at, " stufe ", worst)


func _cross(a: StreetPlanData.Poly, b: StreetPlanData.Poly) -> int:
	var n := 0
	for i: int in a.points.size() - 1:
		for j: int in b.points.size() - 1:
			var p: Variant = Geometry2D.segment_intersects_segment(
				_v(a.points[i]), _v(a.points[i + 1]), _v(b.points[j]), _v(b.points[j + 1])
			)
			if p == null:
				continue
			var q: Vector2 = p
			var ends := [_v(a.points[0]), _v(a.points[-1]), _v(b.points[0]), _v(b.points[-1])]
			var at_end := false
			for e: Vector2 in ends:
				at_end = at_end or e.distance_to(q) < 1.5
			if not at_end:
				n += 1
				if n == 1:
					print("Q  kreuzung bei ", q, " y ", a.points[i].y, " / ", b.points[j].y)
	return n


static func _v(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)
