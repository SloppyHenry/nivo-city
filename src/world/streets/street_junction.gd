class_name StreetJunction
extends RefCounted
## Kreuzungen als Verbünde (Cluster): jeder Knoten bekommt sein Modell aus
## [StreetNodeShape]; Knoten, deren Flächen sich überlappen oder deren Kante
## kürzer als beide Abzüge plus [constant StreetRules.MIN_RIBBON] ist, bilden
## einen Verbund. Die Kante dazwischen wird "absorbiert" (kein Ribbon, Streifen
## in der Fläche). Aus den vereinigten Umrissen entstehen je Verbund Asphalt-,
## Gehweg- und Kantsteinflächen ([method clusters]).

## Länge der Hilfsstreifen für Schnitt-Tests in m.
const STRIP_LEN := 200.0
## Flächen kleiner als das gelten nicht als Überlappung (m²).
const MIN_OVERLAP_AREA := 0.05


## Ein Verbund aus einem oder mehreren Knoten mit den fertigen Flächen.
class Cluster:
	extends RefCounted
	var nodes: Array[int] = []
	var edges: Array[int] = []
	var absorbed: Array[int] = []
	var asphalt: Array = []
	var sidewalk: Array = []
	var curb: Array = []
	var hull: Array = []


## Pro Knoten: "polys" (Fahrbahnfläche des Verbunds), "hull" (Gehweg-Außenkante),
## "pull" (Kante -> Abzug ab Knoten), "capped" (Kante -> absorbiert), "cluster",
## "type" (Knotentyp), "shape" ([StreetNodeShape]). Knoten mit nur einem Arm
## fehlen, außer Wendehämmern.
static func junction_data(graph: StreetGraph) -> Dictionary:
	_ensure(graph)
	return graph.junction_cache["data"]


## Alle Verbünde (Array von [Cluster]).
static func clusters(graph: StreetGraph) -> Array:
	_ensure(graph)
	return graph.junction_cache["clusters"]


## Absorbierte Kanten (Kantenindex -> true).
static func absorbed(graph: StreetGraph) -> Dictionary:
	_ensure(graph)
	return graph.junction_cache["absorbed"]


static func _ensure(graph: StreetGraph) -> void:
	if not graph.junction_cache.is_empty():
		return
	var shapes := {}
	var inc := incidence(graph)
	for n: int in graph.nodes.size():
		var deg := inc[n].size()
		if deg >= 2 or (deg == 1 and graph.cul_nodes.has(n)):
			shapes[n] = StreetNodeShape.build(graph, n, graph.cul_nodes.has(n), inc[n])
	var gone := _absorbed_edges(graph, shapes)
	var groups := StreetCluster.group(graph, shapes, gone)
	var list: Array = []
	var data := {}
	for g: Array in groups:
		var cl := StreetCluster.make(graph, shapes, g, gone, inc)
		list.append(cl)
		for n: int in cl.nodes:
			data[n] = _node_entry(shapes[n], cl, list.size() - 1, gone)
	graph.junction_cache = {"data": data, "clusters": list, "absorbed": gone}


static func _node_entry(
	shape: StreetNodeShape, cl: Cluster, idx: int, gone: Dictionary
) -> Dictionary:
	var capped := {}
	for k: int in shape.arms.size():
		capped[shape.arms[k]["i"]] = gone.has(shape.arms[k]["i"])
	return {
		"polys": cl.asphalt,
		"hull": cl.hull,
		"pull": shape.cut_of,
		"pull_sw": shape.cut_sw_of,
		"capped": capped,
		"cluster": idx,
		"type": shape.type,
		"shape": shape
	}


## Kanten, die kürzer sind als beide Abzüge plus Mindest-Ribbon.
static func _absorbed_edges(graph: StreetGraph, shapes: Dictionary) -> Dictionary:
	var out := {}
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		var cut := 0.0
		for n: int in [e.a, e.b]:
			if shapes.has(n):
				cut += shapes[n].cut_of.get(i, 0.0)
		if StreetMesher.path_length(e.points) < cut + StreetRules.MIN_RIBBON:
			if shapes.has(e.a) or shapes.has(e.b):
				out[i] = true
	return out


## Inzidente Kanten je Knoten in aufsteigender Reihenfolge (ein Durchlauf über
## alle Kanten statt einer Suche je Knoten).
static func incidence(graph: StreetGraph) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	out.resize(graph.nodes.size())
	for i: int in graph.edges.size():
		var e := graph.edges[i]
		for n: int in [e.a] if e.a == e.b else [e.a, e.b]:
			var list := out[n]
			list.append(i)  # Werttyp: ergänzen und zurückschreiben
			out[n] = list
	return out


## Arme des Knotens [n]: je inzidenter Kante {"i", "dir", "half", "band", "len", "cls"}.
## [edges]: inzidente Kanten, falls schon bekannt ([method incidence]).
static func arms_of(
	graph: StreetGraph, n: int, edges: PackedInt32Array = PackedInt32Array()
) -> Array:
	var arms: Array = []
	var list := edges
	if list.is_empty():
		list = PackedInt32Array(range(graph.edges.size()))
	for i: int in list:
		var e := graph.edges[i]
		if e.a == n or e.b == n:
			var arm := {"i": i, "dir": end_tangent(e, n, graph), "cls": e.cls}
			arm["half"] = StreetGraph.road_half(e.cls)
			arm["band"] = StreetGraph.band_half(e.cls)
			arm["len"] = StreetMesher.path_length(e.points)
			arms.append(arm)
	return arms


## Abstand ab Knoten entlang [d_i], ab dem der Halbstreifen (Breite ±[w_i])
## frei vom Halbstreifen des anderen Arms (±[w_j]) ist.
static func overlap_pull(d_i: Vector2, w_i: float, d_j: Vector2, w_j: float) -> float:
	var a := rect(Vector2.ZERO, d_i, 0.0, STRIP_LEN, w_i)
	var b := rect(Vector2.ZERO, d_j, 0.0, STRIP_LEN, w_j)
	var best := 0.0
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
		for v: Vector2 in poly:
			best = maxf(best, v.dot(d_i))
	return best


## Rechteck entlang [dir] ab [c] von [s0] bis [s1], lateral ±[half].
static func rect(c: Vector2, dir: Vector2, s0: float, s1: float, half: float) -> PackedVector2Array:
	var perp := Vector2(-dir.y, dir.x) * half
	return PackedVector2Array(
		[c + dir * s0 - perp, c + dir * s0 + perp, c + dir * s1 + perp, c + dir * s1 - perp]
	)


## Tangente der Kante [e] am Knoten [n] (Richtung vom Knoten weg): Richtung
## des ersten bzw. letzten Polylinien-Segments, nicht die Sehne zum Nachbarn.
static func end_tangent(e: StreetGraph.Edge, n: int, graph: StreetGraph) -> Vector2:
	var pts := e.points
	var p := Vector2.ZERO
	if pts.size() >= 2:
		var k := pts.size()
		p = Vector2(pts[1].x - pts[0].x, pts[1].z - pts[0].z)
		if e.a != n:
			p = Vector2(pts[k - 2].x - pts[k - 1].x, pts[k - 2].z - pts[k - 1].z)
	else:
		var other: int = e.b if e.a == n else e.a
		p = Vector2(
			graph.nodes[other].x - graph.nodes[n].x, graph.nodes[other].z - graph.nodes[n].z
		)
	return p.normalized() if p.length_squared() > 1e-12 else Vector2(1, 0)
