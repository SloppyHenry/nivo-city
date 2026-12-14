extends "res://tests/test_case.gd"
## Tests for BlockFinder: area balance 904² ± 3 %, no block points
## on street bands, Broadway triangles at the four bw squares, synthetic
## blocks (square; an area that is too small is discarded).

const PLAN := "res://resources/city/street_plan.json"
const HALF := 452
const SIZE := 904


## Square 100x100 (four GRID edges) in an area "testgebiet".
func _square_graph(size: float) -> Array:
	var h := size * 0.5
	var mk := func(a: Vector2, b: Vector2) -> Dictionary:
		return {
			"cls": StreetGraph.Class.GRID, "points": [Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y)]
		}
	var polys := [
		mk.call(Vector2(-h, -h), Vector2(h, -h)),
		mk.call(Vector2(h, -h), Vector2(h, h)),
		mk.call(Vector2(h, h), Vector2(-h, h)),
		mk.call(Vector2(-h, h), Vector2(-h, -h)),
	]
	var graph := StreetGraph.build_from_polys(polys)
	var plan := StreetPlanData.new()
	plan.half_extent = 452.0
	var area := StreetPlanData.Area.new()
	area.name = "testgebiet"
	area.rect = Rect2(-452, -452, 904, 904)
	plan.areas.append(area)
	return [graph, plan]


## Synthetic: square 100x100 GRID -> one block 86x86 (band_half GRID = 7).
func test_square_block() -> void:
	var pair: Array = _square_graph(100.0)
	var blocks := BlockFinder.find(pair[0], pair[1], GroundHeight.new())
	var inner: Array = []
	for b: BlockFinder.Block in blocks:
		if not b.outer:
			inner.append(b)
	assert_eq(inner.size(), 1, "Genau ein Innen-Block")
	var b: BlockFinder.Block = inner[0]
	assert_eq(b.polygon.size(), 4, "Vier Ecken")
	assert_true(absf(b.area - 86.0 * 86.0) < 1.0, "Fläche 86², ist %.1f" % b.area)
	assert_eq(b.area_name, "testgebiet")
	assert_eq(b.base_height, 0.0, "Flach = 0")
	for p: Vector2 in b.polygon:
		var d_min := INF
		for e: StreetGraph.Edge in pair[0].edges:
			d_min = minf(d_min, StreetGraph.polyline_distance(p, e.points))
		assert_true(
			absf(d_min - 7.0) < 0.01, "Ecke im Abstand 7 zur nächsten Kante, ist %.3f" % d_min
		)


## Synthetic: square 5x5 (inner face 25 m² < 30 m²) -> discarded.
func test_small_face_dropped() -> void:
	var pair: Array = _square_graph(5.0)
	var blocks := BlockFinder.find(pair[0], pair[1], GroundHeight.new())
	var inner := 0
	for b: BlockFinder.Block in blocks:
		if not b.outer:
			inner += 1
	assert_eq(inner, 0, "Kleines Face verworfen")


## Real plan: blocks + street bands cover 904² ± 3 % (grid 1 px = 1 m).
func test_real_area_balance() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var blocks := BlockFinder.find(graph, plan, GroundHeight.new())
	var road := PackedByteArray()
	road.resize(SIZE * SIZE)
	_mark_road_bands(graph, road)
	var filled := PackedByteArray()
	filled.resize(SIZE * SIZE)
	for b: BlockFinder.Block in blocks:
		if not b.outer:
			_fill_block(b.polygon, filled)
	# Inner faces (unshrunk) partition the map; their complement is
	# the outer block. So road + blocks + outer cover the 904².
	var facemask := PackedByteArray()
	facemask.resize(SIZE * SIZE)
	for face: Dictionary in BlockFinder._faces(graph):
		if face["signed"] > 0.0:
			_fill_block(_face_poly(graph, face), facemask)
	var union := 0
	var road_px := 0
	var fill_px := 0
	for i in SIZE * SIZE:
		if road[i] == 1:
			road_px += 1
		if filled[i] == 1:
			fill_px += 1
		if road[i] == 1 or filled[i] == 1 or facemask[i] == 0:
			union += 1
	var total := SIZE * SIZE
	assert_true(road_px > 200000, "road_px=%d" % road_px)
	assert_true(fill_px > 100000, "fill_px=%d" % fill_px)
	assert_true(
		absf(union - total) <= 0.03 * total,
		"Bilanz %d von %d (%.2f %%)" % [union, total, 100.0 * (union - total) / total]
	)


## Real plan: no corner point of an inner block lies on a street band.
func test_no_block_point_on_road_band() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var blocks := BlockFinder.find(graph, plan, GroundHeight.new())
	for b: BlockFinder.Block in blocks:
		if b.outer:
			continue
		for p: Vector2 in b.polygon:
			for e: StreetGraph.Edge in graph.edges:
				var band := StreetGraph.band_half(e.cls)
				var d := StreetGraph.polyline_distance(p, e.points)
				var ok := d >= band - 0.5
				if not ok:
					# near junctions: bands overlap in the node area
					for kn: int in [e.a, e.b]:
						for m: int in [kn] + graph.neighbors(kn):
							var q := Vector2(graph.nodes[m].x, graph.nodes[m].z)
							var mb := 0.0
							for c: int in graph.node_classes[m]:
								mb = maxf(mb, StreetGraph.band_half(c))
							if p.distance_to(q) < band + mb:
								ok = true
				assert_true(ok, "Blockpunkt %s zu nah an Kante %d (%.2f m)" % [str(p), e.a, d])


## Real plan: at the bw squares with Broadway passing through, one triangle each is
## found or absorbed by the square; at the park gate (Broadway end) the turnaround is at the square.
func test_broadway_triangles_at_plazas() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var blocks := BlockFinder.find(graph, plan, GroundHeight.new())
	var bw: Array[StreetPlanData.Plaza] = []
	for pl: StreetPlanData.Plaza in plan.plazas:
		if pl.kind == "bw":
			bw.append(pl)
	assert_eq(bw.size(), 8, "Acht bw-Plätze im Plan (4 + 4 Sternknoten-Plätze, P1)")
	for pl: StreetPlanData.Plaza in bw:
		var center := Vector2(pl.center.x, pl.center.z)
		var found := 0
		for b: BlockFinder.Block in blocks:
			if b.outer or b.polygon.size() != 3:
				continue
			var c := Vector2.ZERO
			for p: Vector2 in b.polygon:
				c += p
			c /= float(b.polygon.size())
			if c.distance_to(center) < 80.0:
				found += 1
		var end_near := false
		for n: int in graph.nodes.size():
			if graph.degree_of(n) != 1:
				continue
			if Vector2(graph.nodes[n].x, graph.nodes[n].z).distance_to(center) < 10.0:
				end_near = true
		# GRID lanes end at the ellipse edge; the triangles merge into the square.
		var absorbed := true
		for e: StreetGraph.Edge in graph.edges:
			if e.cls == StreetGraph.Class.GRID:
				for pt: Vector3 in e.points:
					if StreetPlazas.in_ellipse(pl, Vector2(pt.x, pt.z), 0.98):
						absorbed = false
		assert_true(
			found >= 1 or end_near or absorbed, "Dreieck, Straßenende oder Platz an %s" % pl.name
		)


## Node polygon of a face as PackedVector2Array.
func _face_poly(graph: StreetGraph, face: Dictionary) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for n: int in face["nodes"]:
		poly.append(Vector2(graph.nodes[n].x, graph.nodes[n].z))
	return poly


## Marks the street bands (circle around every point along the edges).
func _mark_road_bands(graph: StreetGraph, road: PackedByteArray) -> void:
	for e: StreetGraph.Edge in graph.edges:
		var r := StreetGraph.band_half(e.cls)
		for j: int in e.points.size() - 1:
			var a := Vector2(e.points[j].x, e.points[j].z)
			var b := Vector2(e.points[j + 1].x, e.points[j + 1].z)
			var steps := maxi(1, int((b - a).length() / 0.5))
			for s in steps + 1:
				_mark_disc(a.lerp(b, float(s) / steps), r, road)


## Marks a circle around [c] with radius [r] in the grid.
func _mark_disc(c: Vector2, r: float, road: PackedByteArray) -> void:
	var ri := int(ceil(r))
	for dy in range(-ri, ri + 1):
		var rem := r * r - float(dy * dy)
		if rem < 0.0:
			continue
		var dxm := int(floor(sqrt(rem)))
		for dx in range(-dxm, dxm + 1):
			var px := int(round(c.x)) + HALF + dx
			var pz := int(round(c.y)) + HALF + dy
			if px < 0 or px >= SIZE or pz < 0 or pz >= SIZE:
				continue
			road[pz * SIZE + px] = 1


## Fills the block polygon via even-odd test in the grid.
func _fill_block(poly: PackedVector2Array, filled: PackedByteArray) -> void:
	var min_p := poly[0]
	var max_p := poly[0]
	for p: Vector2 in poly:
		min_p = min_p.min(p)
		max_p = max_p.max(p)
	for pz in range(int(floor(min_p.y)) + HALF, int(ceil(max_p.y)) + HALF + 1):
		for px in range(int(floor(min_p.x)) + HALF, int(ceil(max_p.x)) + HALF + 1):
			if px < 0 or px >= SIZE or pz < 0 or pz >= SIZE:
				continue
			if _point_in_poly(Vector2(px - HALF + 0.5, pz - HALF + 0.5), poly):
				filled[pz * SIZE + px] = 1


## Even-Odd-Punkt-in-Polygon-Test.
static func _point_in_poly(p: Vector2, poly: PackedVector2Array) -> bool:
	var inside := false
	var j := poly.size() - 1
	for i in poly.size():
		var a := poly[i]
		var b := poly[j]
		if (a.y > p.y) != (b.y > p.y):
			var xc := a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x)
			if p.x < xc:
				inside = not inside
		j = i
	return inside


## Synthetic: round square (r 20) in the middle of the 100 square -> block split,
## area smaller by the circle's area, no block point in the square.
func test_plaza_cut_from_block() -> void:
	var pair: Array = _square_graph(100.0)
	var plaza := StreetPlanData.Plaza.new()
	plaza.kind = "rund"
	plaza.radius = 20.0
	pair[1].plazas.append(plaza)
	var blocks := BlockFinder.find(pair[0], pair[1], GroundHeight.new())
	var area := 0.0
	for b: BlockFinder.Block in blocks:
		if b.outer:
			continue
		area += b.area
		assert_true(b.area > 0.0, "Stück mit positiver Fläche")
		for p: Vector2 in b.polygon:
			assert_true(p.length() > 19.5, "Blockpunkt nicht im Platz: %s" % p)
	var hole := 86.0 * 86.0 - PI * 400.0
	assert_true(absf(area - hole) < 40.0, "Fläche ohne Platz %.0f, ist %.0f" % [hole, area])


## Real plan: no inner block covers a square.
func test_real_plan_blocks_free_of_plazas() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var blocks := BlockFinder.find(StreetGraph.build(plan), plan, GroundHeight.new())
	for p: StreetPlanData.Plaza in plan.plazas:
		var outline := StreetPlazas.outline(p)
		for b: BlockFinder.Block in blocks:
			if b.outer:
				continue
			var a := 0.0
			for o: PackedVector2Array in Geometry2D.intersect_polygons(b.polygon, outline):
				a += absf(BlockPlazaCut._area(o))
			assert_true(a < 1.0, "%s: Block überdeckt %.1f m²" % [p.name, a])


## The buildable area rounds the corners like the sidewalk back edge:
## the block corner itself is not buildable, the edge middle is.
func test_clear_area_rounds_corners() -> void:
	var pair: Array = _square_graph(100.0)
	var blocks := BlockFinder.find(pair[0], pair[1], GroundHeight.new())
	for b: BlockFinder.Block in blocks:
		if b.outer:
			continue
		assert_true(b.clear.size() > 4, "rounded corners add points")
		assert_true(absf(BlockFinder._shoelace(b.clear)) < b.area, "smaller than the block")
		var corner := b.polygon[0]
		var mid := (b.polygon[0] + b.polygon[1]) * 0.5
		var inward := (b.polygon[2] - b.polygon[0]).normalized()
		assert_false(Geometry2D.is_point_in_polygon(corner + inward * 0.5, b.clear), "corner cut")
		assert_true(Geometry2D.is_point_in_polygon(mid + inward * 1.0, b.clear), "edge buildable")
