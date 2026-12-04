class_name StreetCluster
extends RefCounted
## Bildet Kreuzungsverbünde und deren Flächen (siehe [StreetJunction]).


## Gruppiert Knoten mit Modell: verbunden über absorbierte Kanten oder
## überlappende Gehweg-Umrisse. Rückgabe: Array von Array[int].
static func group(graph: StreetGraph, shapes: Dictionary, gone: Dictionary) -> Array:
	var parent := {}
	for n: int in shapes:
		parent[n] = n
	for i: int in gone:
		var e := graph.edges[i]
		if shapes.has(e.a) and shapes.has(e.b):
			_join(parent, e.a, e.b)
	var keys: Array = shapes.keys()
	for x: int in keys.size():
		for y: int in range(x + 1, keys.size()):
			if _overlap(shapes[keys[x]], shapes[keys[y]]):
				_join(parent, keys[x], keys[y])
	var groups := {}
	for n: int in keys:
		var r := _find(parent, n)
		if not groups.has(r):
			groups[r] = []
		groups[r].append(n)
	return groups.values()


static func _find(parent: Dictionary, n: int) -> int:
	while parent[n] != n:
		n = parent[n]
	return n


static func _join(parent: Dictionary, a: int, b: int) -> void:
	parent[_find(parent, a)] = _find(parent, b)


## Überlappen sich die Gehweg-Umrisse zweier Knoten spürbar?
static func _overlap(a: StreetNodeShape, b: StreetNodeShape) -> bool:
	if a.center.distance_to(b.center) > 120.0 or a.band.size() < 3 or b.band.size() < 3:
		return false
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(a.band, b.band):
		if not Geometry2D.is_polygon_clockwise(poly):
			if StreetPolygons.area(poly) > StreetJunction.MIN_OVERLAP_AREA:
				return true
	return false


## Flächen eines Verbunds: vereinigte Umrisse plus Streifen absorbierter Kanten.
## [inc]: inzidente Kanten je Knoten ([method StreetJunction.incidence]); leer =
## alle Kanten durchsuchen.
static func make(
	graph: StreetGraph,
	shapes: Dictionary,
	nodes: Array,
	gone: Dictionary,
	inc: Array[PackedInt32Array] = []
) -> StreetJunction.Cluster:
	var cl := StreetJunction.Cluster.new()
	var a_list: Array = []
	var c_list: Array = []
	var b_list: Array = []
	for n: int in nodes:
		cl.nodes.append(n)
		var s: StreetNodeShape = shapes[n]
		a_list.append(s.asphalt)
		c_list.append(s.curb)
		b_list.append(s.band)
	cl.edges = _edges_of(graph, nodes, inc)
	for i: int in gone:
		var e := graph.edges[i]
		if nodes.has(e.a) or nodes.has(e.b):
			cl.absorbed.append(i)
			var half := StreetGraph.road_half(e.cls)
			var r := span(e, i, shapes, false)
			var r_sw := span(e, i, shapes, true)
			_add_strip(a_list, e, half, r)
			_add_strip(c_list, e, half + StreetRules.CURB_WIDTH, r)
			_add_strip(b_list, e, StreetGraph.band_half(e.cls), r_sw)
	cl.asphalt = StreetPolygons.drop_rests(StreetPolygons.union(a_list))
	cl.hull = StreetPolygons.drop_rests(StreetPolygons.union(b_list))
	var road: Array = cl.asphalt.duplicate()
	for i: int in cl.edges:
		if not cl.absorbed.has(i):
			road.append(strip(graph.edges[i], StreetGraph.road_half(graph.edges[i].cls)))
	road = StreetPolygons.union(road)
	cl.sidewalk = StreetPolygons.subtract(cl.hull, road)
	cl.curb = StreetPolygons.subtract(StreetPolygons.union(c_list), road)
	return cl


## Kanten mit einem Ende in [nodes], aufsteigend und ohne Doppelte.
static func _edges_of(graph: StreetGraph, nodes: Array, inc: Array[PackedInt32Array]) -> Array[int]:
	var out: Array[int] = []
	if inc.is_empty():
		for i: int in graph.edges.size():
			if nodes.has(graph.edges[i].a) or nodes.has(graph.edges[i].b):
				out.append(i)
		return out
	var seen := {}
	for n: int in nodes:
		for i: int in inc[n]:
			seen[i] = true
	out.assign(seen.keys())
	out.sort()
	return out


## Bereich [s0, s1] einer verschmolzenen Kante zwischen den Abzügen ihrer
## Knoten: davor liegen die Knotenpolygone (z. B. ein Taper), der Streifen
## darf dort nicht in voller Breite überstehen.
static func span(e: StreetGraph.Edge, i: int, shapes: Dictionary, sw: bool) -> Vector2:
	var len := StreetMesher.path_length(e.points)
	var s0 := 0.0
	var s1 := len
	for end: int in [e.a, e.b]:
		if not shapes.has(end):
			continue
		var sh: StreetNodeShape = shapes[end]
		var c: float = (sh.cut_sw_of if sw else sh.cut_of).get(i, 0.0)
		if end == e.a:
			s0 = maxf(s0, c - 0.05)
		else:
			s1 = minf(s1, len - c + 0.05)
	return Vector2(s0, s1)


static func _add_strip(list: Array, e: StreetGraph.Edge, w: float, span: Vector2) -> void:
	if span.y - span.x > 0.1:
		list.append(strip(e, w, span.x, span.y))


## Streifen ±[w] um die Polylinie der Kante (Ribbon-Querschnitte mit Gehrung).
static func strip(
	e: StreetGraph.Edge, w: float, s0: float = 0.0, s1: float = -1.0
) -> PackedVector2Array:
	if s1 < 0.0:
		s1 = StreetMesher.path_length(e.points)
	var fr := StreetMesher.frames(e.points, s0, s1)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for f: Array in fr:
		var pos := Vector2(f[0].x, f[0].z)
		left.append(pos + f[1] * w)
		right.append(pos - f[1] * w)
	right.reverse()
	left.append_array(right)
	return left


## Höhen für viele Punkte auf einmal; rechnet in Rust ([StreetHeightRust]),
## falls geladen, sonst Punkt für Punkt mit [method height_at].
static func heights_at(
	graph: StreetGraph, cl: StreetJunction.Cluster, pts: PackedVector2Array
) -> PackedFloat64Array:
	if StreetHeightRust.active():
		return StreetHeightRust.heights_at(graph, cl, pts)
	var out := PackedFloat64Array()
	for p: Vector2 in pts:
		out.append(height_at(graph, cl, p))
	return out


## Höhe der Fläche bei [p]: y des nächsten Punkts auf den Kanten des Verbunds.
static func height_at(graph: StreetGraph, cl: StreetJunction.Cluster, p: Vector2) -> float:
	var best := INF
	var y := 0.0
	for i: int in cl.edges:
		var pts := graph.edges[i].points
		for j: int in pts.size() - 1:
			var a := Vector2(pts[j].x, pts[j].z)
			var seg := Vector2(pts[j + 1].x, pts[j + 1].z) - a
			var len2 := seg.length_squared()
			var t := 0.0 if len2 < 1e-12 else clampf((p - a).dot(seg) / len2, 0.0, 1.0)
			var d := p.distance_squared_to(a + seg * t)
			if d < best:
				best = d
				y = lerpf(pts[j].y, pts[j + 1].y, t)
	return y
