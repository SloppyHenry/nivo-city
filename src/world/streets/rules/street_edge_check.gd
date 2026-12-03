class_name StreetEdgeCheck
extends RefCounted
## Rand-Regeln (siehe `docs/technik/STRASSENREGELN.md`):
##   edge_step: Fahrbahn-/Gehweg-Rand springt am Übergang Kreuzungsfläche ->
##              Ribbon um mehr als [constant StreetRules.MAX_EDGE_STEP],
##   shard:     schmale Flächenreste: Gehweg der Verbünde (MIN_SHARD_WIDTH/
##              MIN_SHARD_AREA) und Platzpflaster (MIN_PIECE_WIDTH/MIN_PIECE_AREA);
##              zu klein oder beim Schrumpfen um die halbe Breite fast ganz weg.

## Abstand vor dem Ribbon-Anfang, an dem der Rand gemessen wird (m).
const PROBE := 0.1


static func run(report: StreetReport, graph: StreetGraph, paved: Array) -> void:
	var jd := StreetJunction.junction_data(graph)
	var gone := StreetJunction.absorbed(graph)
	var shapes := {}
	for k: int in jd:
		shapes[k] = jd[k]["shape"]
	for n: int in jd:
		if graph.cul_nodes.has(n):
			continue  # Wendehammer-Scheibe ist absichtlich breiter.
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


## Querschnitt bei Arc [s]: Mitte und Linksnormale.
static func _cross(e: StreetGraph.Edge, s: float) -> Array:
	var at := StreetMesher.point_at(e.points, s)
	return [Vector2(at[0].x, at[0].z), Vector2(-at[1].y, at[1].x)]


## Ribbon-Anfang: knapp vor dem Abzug, knapp außerhalb der Ribbon-Breite darf
## das Knotenpolygon nicht mehr liegen (sonst steht es als Stufe über).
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


## Reicht der Arm eines Knotens bis zum Nachbarknoten (verschmolzene Kante),
## müssen seine Endecken (volle Breite) im Polygon des Nachbarn liegen; sonst
## ragt die Fläche als Stufe über dessen Rand (z. B. vor einem Taper).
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
