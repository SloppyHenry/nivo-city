class_name StreetPlazas
extends RefCounted
## Squares: paved areas for the four Broadway ellipses and the
## round squares. The area leaves out the street bands (roadway + sidewalk) and
## junction areas of the edges passing through. Grid lanes (GRID) that run
## into a Broadway ellipse end at its edge ([method clip_roads]).

## Points per ellipse/circle.
const SEGMENTS := 48
## Height of the paved area above the edge y (sidewalk height).
const LIFT := StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT


## Paved area of all squares plus triangle count.
class PlazaSet:
	extends RefCounted
	var paved := StreetMesher.Surface.new()
	## Paving polygons after cutting out (for the rule check).
	var pieces: Array = []
	var tri_counts := {}


## Outline of a square as a polygon (xz).
static func outline(p: StreetPlanData.Plaza) -> PackedVector2Array:
	var c := Vector2(p.center.x, p.center.z)
	var pts := PackedVector2Array()
	var bw := p.kind == "bw"
	var rot := deg_to_rad(p.angle_deg)
	for i: int in SEGMENTS:
		var t := TAU * float(i) / SEGMENTS
		var local := (
			Vector2(cos(t) * p.rx, sin(t) * p.ry) if bw else Vector2(cos(t), sin(t)) * p.radius
		)
		pts.append(c + local.rotated(rot) if bw else c + local)
	return pts


## Distance (m) from the square's center within which street bands cut its paving.
static func reach_of(p: StreetPlanData.Plaza) -> float:
	return maxf(p.radius, maxf(p.rx, p.ry)) + 30.0


## [param swept]: paving fitted to the swept junctions (mesh); false gives the classic
## outline (building plots, same with and without sweep).
static func build(graph: StreetGraph, plan: StreetPlanData, swept := true) -> PlazaSet:
	var was := StreetSweep.begin(graph, swept)
	var out := _build(graph, plan)
	StreetSweep.finish(graph, was)
	return out


static func _build(graph: StreetGraph, plan: StreetPlanData) -> PlazaSet:
	var out := PlazaSet.new()
	var jd := StreetJunction.junction_data(graph)
	for p: StreetPlanData.Plaza in plan.plazas:
		var pieces := _pieces(graph, p, jd)
		if StreetSweep.active(graph):
			pieces = StreetPolygons.union(pieces + _classic(graph, p))
		out.pieces.append_array(pieces)
		var sink := StreetPlazaRim.SINK if StreetSweep.active(graph) else 0.0
		_emit(out.paved, pieces, p.center.y + LIFT - sink)
	out.tri_counts = {"paved": out.paved.tris}
	return out


## Classic pieces of [param p] (outside the sweep scope): the swept paving also covers
## them, so square furniture planned on them ([CityBuildings]) stands on paving.
static func _classic(graph: StreetGraph, p: StreetPlanData.Plaza) -> Array:
	var was := StreetSweep.begin(graph, false)
	var out := _pieces(graph, p, StreetJunction.junction_data(graph))
	StreetSweep.finish(graph, was)
	return out


## Paved pieces of one square: its outline minus street bands and junction areas.
static func _pieces(graph: StreetGraph, p: StreetPlanData.Plaza, jd: Dictionary) -> Array:
	var done := {}
	var parts: Array = [outline(p)]
	var reach := reach_of(p)
	var c := Vector2(p.center.x, p.center.z)
	var swept := StreetSweep.active(graph)
	if swept:
		parts = StreetPlazaRim.grown(parts, graph, c, reach)
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		if StreetGraph.polyline_distance(c, e.points) > reach:
			continue
		parts = StreetPlazaRim.cut_ribbon(parts, graph, i, jd) if swept else _cut_edge(parts, e)
	var node_reach := reach + (StreetPlazaRim.CLUSTER_REACH if swept else 0.0)
	for n: int in graph.nodes.size():
		if Vector2(graph.nodes[n].x, graph.nodes[n].z).distance_to(c) > node_reach:
			continue
		if swept:
			parts = StreetPlazaRim.cut_junction(parts, graph, n, jd, done)
			continue
		for poly: PackedVector2Array in jd.get(n, {}).get("hull", []):
			parts = _subtract(parts, poly)
	# Cutting splits the paving; joined again, no part is dropped as too small a leftover.
	return StreetPolygons.open_parts(StreetPolygons.union(parts) if swept else parts)


## Subtracts the edge's band (±band_half) from the areas as one polygon —
## outline from the ribbon cross-sections (mitered), so that at kink points
## neither paving wedges nor seam slivers stay over the roadway.
static func _cut_edge(parts: Array, e: StreetGraph.Edge) -> Array:
	var half := StreetGraph.band_half(e.cls)
	var fr := StreetMesher.frames(e.points, 0.0, StreetMesher.path_length(e.points))
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for f: Array in fr:
		var pos := Vector2(f[0].x, f[0].z)
		var off: Vector2 = f[1] * half
		left.append(pos + off)
		right.append(pos - off)
	right.reverse()
	left.append_array(right)
	return _subtract(parts, left)


static func _subtract(parts: Array, cutter: PackedVector2Array) -> Array:
	var out: Array = []
	for part: PackedVector2Array in parts:
		out.append_array(Geometry2D.clip_polygons(part, cutter))
	return out


## Triangulated areas (holes, i.e. clockwise, are dropped).
static func _emit(surf: StreetMesher.Surface, parts: Array, y: float) -> void:
	for poly: PackedVector2Array in parts:
		if poly.size() < 3 or Geometry2D.is_polygon_clockwise(poly):
			continue
		var idx := Geometry2D.triangulate_polygon(poly)
		for t: int in range(0, idx.size(), 3):
			var a := poly[idx[t]]
			var b := poly[idx[t + 1]]
			var c := poly[idx[t + 2]]
			if absf((b - a).cross(c - a)) < 4e-4:
				continue
			surf.add_tri(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y))


## Is [pt] inside the Broadway ellipse of [p]?
static func in_ellipse(p: StreetPlanData.Plaza, pt: Vector2, scale: float = 1.0) -> bool:
	var local := (pt - Vector2(p.center.x, p.center.z)).rotated(-deg_to_rad(p.angle_deg))
	return pow(local.x / (p.rx * scale), 2.0) + pow(local.y / (p.ry * scale), 2.0) < 1.0


## Cuts GRID polylines off at the Broadway ellipses: the part inside
## is dropped. [polys]: array of {"cls", "points"}; returns a new list.
static func clip_roads(polys: Array, plan: StreetPlanData) -> Array:
	var out: Array = []
	for poly: Dictionary in polys:
		if poly["cls"] != StreetGraph.Class.GRID:
			out.append(poly)
			continue
		var pieces: Array = [poly["points"]]
		for p: StreetPlanData.Plaza in plan.plazas:
			if p.kind == "bw":
				pieces = _clip_pieces(pieces, p)
		for pts: Array in pieces:
			out.append({"cls": poly["cls"], "points": pts})
	return out


## Endpoints of GRID polylines at the edge of a Broadway ellipse (the lane ends
## there on purpose, no connection to Broadway inside the square).
static func rim_points(polys: Array, plan: StreetPlanData) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for poly: Dictionary in polys:
		if poly["cls"] != StreetGraph.Class.GRID:
			continue
		var pts: Array = poly["points"]
		for pt: Vector3 in [pts[0], pts[pts.size() - 1]]:
			for p: StreetPlanData.Plaza in plan.plazas:
				var v := Vector2(pt.x, pt.z)
				if p.kind == "bw" and in_ellipse(p, v, 1.02) and not in_ellipse(p, v, 0.98):
					out.append(v)
	return out


static func _clip_pieces(pieces: Array, p: StreetPlanData.Plaza) -> Array:
	var out: Array = []
	for pts: Array in pieces:
		var cur: Array[Vector3] = []
		for j: int in pts.size() - 1:
			var a: Vector3 = pts[j]
			var b: Vector3 = pts[j + 1]
			var ts := _crossings(a, b, p)
			var bounds: Array[float] = [0.0]
			bounds.append_array(ts)
			bounds.append(1.0)
			for k: int in bounds.size() - 1:
				var t0 := bounds[k]
				var t1 := bounds[k + 1]
				var mid := a.lerp(b, (t0 + t1) * 0.5)
				if in_ellipse(p, Vector2(mid.x, mid.z)):
					if cur.size() >= 2:
						out.append(cur)
					cur = []
				else:
					if cur.is_empty():
						cur.append(a.lerp(b, t0))
					cur.append(a.lerp(b, t1))
		if cur.size() >= 2:
			out.append(cur)
	return out


## Parameters t in (0,1) where the segment a→b crosses the ellipse edge.
static func _crossings(a: Vector3, b: Vector3, p: StreetPlanData.Plaza) -> Array[float]:
	var rot := -deg_to_rad(p.angle_deg)
	var c := Vector2(p.center.x, p.center.z)
	var la := (Vector2(a.x, a.z) - c).rotated(rot)
	var lb := (Vector2(b.x, b.z) - c).rotated(rot)
	var d := lb - la
	var ka := Vector2(la.x / p.rx, la.y / p.ry)
	var kd := Vector2(d.x / p.rx, d.y / p.ry)
	var qa := kd.dot(kd)
	var qb := 2.0 * ka.dot(kd)
	var qc := ka.dot(ka) - 1.0
	var out: Array[float] = []
	if qa < 1e-12:
		return out
	var disc := qb * qb - 4.0 * qa * qc
	if disc <= 0.0:
		return out
	var sq := sqrt(disc)
	for t: float in [(-qb - sq) / (2.0 * qa), (-qb + sq) / (2.0 * qa)]:
		if t > 1e-6 and t < 1.0 - 1e-6:
			out.append(t)
	return out
