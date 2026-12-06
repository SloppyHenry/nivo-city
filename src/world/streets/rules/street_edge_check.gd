class_name StreetEdgeCheck
extends RefCounted
## Edge rules (see `docs/tech/STREET_RULES.md`):
##   edge_step: roadway/sidewalk edge jumps at the transition junction area ->
##              ribbon by more than [constant StreetRules.MAX_EDGE_STEP],
##   shard:     narrow leftover areas: cluster sidewalk (MIN_SHARD_WIDTH/
##              MIN_SHARD_AREA) and square paving (MIN_PIECE_WIDTH/MIN_PIECE_AREA);
##              too small, or almost gone when shrunk by half the width.

## Distance before the ribbon start at which the edge is measured (m).
const PROBE := 0.1


static func run(report: StreetReport, graph: StreetGraph, paved: Array) -> void:
	var jd := StreetJunction.junction_data(graph)
	var gone := StreetJunction.absorbed(graph)
	var shapes := {}
	for k: int in jd:
		shapes[k] = jd[k]["shape"]
	for n: int in jd:
		if graph.cul_nodes.has(n):
			continue  # The turnaround disc is wider on purpose.
		var sh: StreetNodeShape = jd[n]["shape"]
		for i: int in jd[n]["pull"]:
			var e := graph.edges[i]
			var sw := StreetGraph.SIDEWALK_WIDTH[e.cls] > 0.0
			if gone.has(i):
				var m := e.b if e.a == n else e.a
				if not shapes.has(m):
					continue
				var other: StreetNodeShape = shapes[m]
				var w_a := StreetGraph.road_half(e.cls)
				_reach(report, e, n, sh.cut_of.get(i, 0.0), w_a, other.asphalt)
				if sw:
					var w_b := StreetGraph.band_half(e.cls)
					_reach(report, e, n, sh.cut_sw_of.get(i, 0.0), w_b, other.band)
				continue
			_probe(report, e, n, sh.cut_of.get(i, 0.0), StreetGraph.road_half(e.cls), sh.asphalt)
			if sw:
				_probe(
					report, e, n, sh.cut_sw_of.get(i, 0.0), StreetGraph.band_half(e.cls), sh.band
				)
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		_shards(report, cl.sidewalk, StreetRules.MIN_SHARD_WIDTH, StreetRules.MIN_SHARD_AREA)
	_shards(report, paved, StreetRules.MIN_PIECE_WIDTH, StreetRules.MIN_PIECE_AREA)


## Cross-section at arc [s]: center and left normal.
static func _cross(e: StreetGraph.Edge, s: float) -> Array:
	var at := StreetMesher.point_at(e.points, s)
	return [Vector2(at[0].x, at[0].z), Vector2(-at[1].y, at[1].x)]


## Ribbon start: just before the cutback, just outside the ribbon width the
## node polygon must no longer lie (otherwise it sticks out as a step).
static func _probe(
	report: StreetReport,
	e: StreetGraph.Edge,
	n: int,
	cut: float,
	w: float,
	poly: PackedVector2Array
) -> void:
	var len := StreetMesher.path_length(e.points)
	if cut <= PROBE or cut >= len - 0.5 or poly.size() < 3:
		return
	var c := _cross(e, cut - PROBE if e.a == n else len - cut + PROBE)
	for side: float in [-1.0, 1.0]:
		var q: Vector2 = c[0] + c[1] * side * (w + StreetRules.MAX_EDGE_STEP)
		if Geometry2D.is_point_in_polygon(q, poly):
			report.add("edge_step", q, "Knotenfläche breiter als Straße (%.1f m)" % w)


## If a node's arm reaches the neighbor node (merged edge),
## its end corners (full width) must lie in the neighbor's polygon; otherwise
## the area sticks out over its edge as a step (e.g. before a taper).
static func _reach(
	report: StreetReport,
	e: StreetGraph.Edge,
	n: int,
	cut: float,
	w: float,
	poly: PackedVector2Array
) -> void:
	var len := StreetMesher.path_length(e.points)
	if cut < len - 0.05 or poly.size() < 3:
		return
	var c := _cross(e, len - 0.1 if e.a == n else 0.1)
	for side: float in [-1.0, 1.0]:
		var q: Vector2 = c[0] + c[1] * side * (w - StreetRules.MAX_EDGE_STEP)
		if not Geometry2D.is_point_in_polygon(q, poly):
			report.add("edge_step", q, "Knotenfläche ragt über Nachbarknoten (%.1f m)" % w)


static func _shards(report: StreetReport, polys: Array, width: float, min_area: float) -> void:
	for poly: PackedVector2Array in polys:
		if poly.size() < 3 or Geometry2D.is_polygon_clockwise(poly):
			continue
		var a := StreetPolygons.area(poly)
		var kept := 0.0
		var r := width * 0.5
		for shrunk: PackedVector2Array in Geometry2D.offset_polygon(poly, -r):
			if not Geometry2D.is_polygon_clockwise(shrunk):
				kept += StreetPolygons.area(shrunk)
		if a < min_area or kept < a * StreetRules.SHARD_KEEP:
			var c := Vector2.ZERO
			for v: Vector2 in poly:
				c += v / poly.size()
			report.add(
				"shard", c, "Scherbe %.1f m², Kern %.0f %%" % [a, 100.0 * kept / maxf(a, 1e-6)]
			)
