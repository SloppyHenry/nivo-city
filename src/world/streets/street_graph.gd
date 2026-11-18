class_name StreetGraph
extends RefCounted
## Planarer Straßengraph (S1.3): Knoten = Kreuzungen und Enden, Kanten =
## Polylinien mit Klasse. Reine Daten, keine Nodes. Klassen-Enum und Tabellen
## (Breiten, Steigungslimits) aus `docs/STRASSENNETZ_VORLAGE.md`.

## Straßenklassen, Index = Enum-Wert.
enum Class {
	MAIN, BOULEVARD, COLLECTOR, GRID, RESIDENTIAL, LANE, FOOTPATH, GRAVEL, FOREST, HIGHWAY, RAMP
}

## Fahrbahnbreite gesamt je Klasse (aus der Tabelle der Vorlage). HIGHWAY:
## 2 × 2 Spuren à 3,75 m, 2 m Mittelstreifen, je 3,5 m Standstreifen.
## RAMP: Auf-/Abfahrt, 2 Spuren ohne Gehweg.
const ROAD_WIDTH: Array[float] = [16.0, 22.0, 9.0, 8.0, 6.0, 4.5, 3.0, 3.5, 2.0, 24.0, 8.0]
## Gehwegbreite je Seite je Klasse.
const SIDEWALK_WIDTH: Array[float] = [8.0, 5.0, 3.0, 3.0, 1.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
## Maximale Steigung je Klasse (D9): MAIN/BOULEVARD 6 %, COLLECTOR/GRID 8 %,
## RESIDENTIAL/LANE 10 %, FOOTPATH 12 %, GRAVEL 14 %, FOREST 25 %, HIGHWAY 5 %, RAMP 6 %.
const MAX_GRADE: Array[float] = [0.06, 0.06, 0.08, 0.08, 0.10, 0.10, 0.12, 0.14, 0.25, 0.05, 0.06]

## Klassen, die Autos befahren (D8: RESIDENTIAL/LANE erst ab E10).
const CAR_CLASSES: Array[int] = [
	Class.MAIN, Class.BOULEVARD, Class.COLLECTOR, Class.GRID, Class.HIGHWAY, Class.RAMP
]
## Im Graphen: Autoklassen plus Gassen (gebaut, Blockgrenze; Autos ab E10).
const GRAPH_CLASSES: Array[int] = [0, 1, 2, 3, 9, 10, Class.LANE]

## Toleranz beim Knoten-Merging in Metern.
const NODE_MERGE_M: float = 1.0


## Eine Kante: Knoten [a] und [b], Klasse [cls], Polylinie inklusive Enden.
class Edge:
	extends RefCounted
	## Erster Knoten-Index.
	var a: int = -1
	## Zweiter Knoten-Index.
	var b: int = -1
	## Klasse aus [enum Class].
	var cls: int = Class.GRID
	## Punkte als Vector3; erster/letzter sind die Knoten-Positionen.
	var points: Array[Vector3] = []


## Knoten-Positionen (Vector3); alle Kantenarme eines Knotens teilen sein y.
var nodes: Array[Vector3] = []
## Kanten.
var edges: Array[Edge] = []
## Klassen je Knoten (sortiert, eindeutig).
var node_classes: Array[PackedInt32Array] = []
## Wendehammer-Knoten (Knoten-Index -> true), gesetzt von [StreetNormalizer].
var cul_nodes: Dictionary = {}
## Zwischenspeicher der Kreuzungsflächen ([StreetJunction]); leer = ungültig.
var junction_cache: Dictionary = {}


## Fahrbahnhälfte der Klasse ( halbe Breite ).
static func road_half(cls: int) -> float:
	return ROAD_WIDTH[clampi(cls, 0, ROAD_WIDTH.size() - 1)] * 0.5


## Straße plus Gehweg je Seite: halbe beanspruchte Breite ab Mittellinie.
static func band_half(cls: int) -> float:
	var c := clampi(cls, 0, ROAD_WIDTH.size() - 1)
	return ROAD_WIDTH[c] * 0.5 + SIDEWALK_WIDTH[c]


## Baut den Straßengraphen aus dem Plan: nur [GRAPH_CLASSES] (D8: RESIDENTIAL
## erst ab E10, FOOTPATH nie; LANE ohne Autos). Polylinien an Kreuzungen/Berührungen
## (0,5 m) geteilt, Knoten näher als 1 m gemerged. Schwebende Enden snappen
## an die nächste Kante, isolierte Knoten werden entfernt.
static func build(plan: StreetPlanData) -> StreetGraph:
	var polys: Array = []
	for road: StreetPlanData.Poly in plan.roads:
		if not GRAPH_CLASSES.has(road.cls):
			continue
		polys.append({"cls": road.cls, "points": road.points})
	var clipped := StreetPlazas.clip_roads(polys, plan)
	var graph := build_from_polys(clipped)
	var gates: Array[Vector2] = StreetPlazas.rim_points(clipped, plan)
	for g: StreetPlanData.Point in plan.gates:
		gates.append(Vector2(g.point.x, g.point.z))
	for c: StreetPlanData.Point in plan.cul_de_sacs:
		gates.append(Vector2(c.point.x, c.point.z))
	var plazas: Array[Vector2] = []
	for p: StreetPlanData.Plaza in plan.plazas:
		plazas.append(Vector2(p.center.x, p.center.z))
	GraphSnap.snap_loose_ends(graph, gates, plazas, plan.half_extent)
	GraphSnap.drop_islands(graph)
	graph.compact()
	StreetNormalizer.apply(graph, plan)
	return graph


## Baut den Graphen aus rohen Polylinien (Tests): Array von Dictionaries
## {"cls": int, "points": Array[Vector3]}.
static func build_from_polys(polys: Array) -> StreetGraph:
	var graph := StreetGraph.new()
	var split := GraphGeometry.split_polylines(polys)
	var assignment := _cluster_nodes(split, graph)
	for i: int in split.size():
		graph._add_edge(split[i], assignment[i])
	graph._finish()
	return graph


## Ordnet jeden Polylinien-Punkt einem Knoten zu (Cluster innerhalb 1 m) und
## schreibt die Knoten-Positionen in [graph.nodes]. Rückgabe: Array von
## Array[int], indexgleich zu [polys] (Knotenindex je Punkt).
static func _cluster_nodes(polys: Array, graph: StreetGraph) -> Array:
	var node_pos: Array[Vector3] = []
	var node_sum: Array[Vector3] = []
	var node_count: Array[int] = []
	var assignment: Array = []
	for i: int in polys.size():
		var pts: Array = polys[i]["points"]
		var row: Array[int] = []
		for p: Vector3 in pts:
			row.append(_node_for(p, node_pos, node_sum, node_count))
		assignment.append(row)
	for k: int in node_pos.size():
		if node_count[k] > 0:
			node_pos[k] = node_sum[k] / float(node_count[k])
	graph.nodes = node_pos
	return assignment


## Knoten-Index für [p]: nächster bestehender Knoten innerhalb 1 m auf gleicher
## Ebene, sonst neu.
static func _node_for(
	p: Vector3, node_pos: Array[Vector3], node_sum: Array[Vector3], node_count: Array[int]
) -> int:
	for k: int in node_pos.size():
		var dx := node_pos[k].x - p.x
		var dz := node_pos[k].z - p.z
		var level_ok := absf(node_pos[k].y - p.y) <= GraphGeometry.LEVEL_GAP
		if level_ok and dx * dx + dz * dz < NODE_MERGE_M * NODE_MERGE_M:
			node_sum[k] += p
			node_count[k] += 1
			return k
	node_pos.append(p)
	node_sum.append(p)
	node_count.append(1)
	return node_pos.size() - 1


## Hängt eine geteilte Polylinie als Kante ein (Knoten-Enden, Duplikate weg).
## [row] ist die Knoten-Zuordnung der Polylinie (indexgleich zu ihren Punkten).
func _add_edge(p: Dictionary, row: Array) -> void:
	var pts: Array = p["points"]
	var a: int = row[0]
	var b: int = row[row.size() - 1]
	if a == b:
		return
	for e: Edge in edges:
		if (e.a == a and e.b == b) or (e.a == b and e.b == a):
			return
	var edge := Edge.new()
	edge.a = a
	edge.b = b
	edge.cls = int(p["cls"])
	edge.points = pts.duplicate()
	edge.points[0] = nodes[a]
	edge.points[edge.points.size() - 1] = nodes[b]
	edges.append(edge)


## Entfernt Knoten ohne Kanten und berechnet Klassen/Bereinigung neu.
func compact() -> void:
	_remove_isolated()
	_finish()


## Grad je Knoten und Klassen je Knoten nach dem Einhängen aller Kanten.
func _finish() -> void:
	junction_cache = {}
	node_classes.clear()
	for i: int in nodes.size():
		node_classes.append(PackedInt32Array())
	for e: Edge in edges:
		e.points = GraphGeometry.clean_points(e.points)
		_add_class(e.a, e.cls)
		_add_class(e.b, e.cls)


## Nächster Punkt auf der Polylinie zu [p]: [Vector2, segment index].
static func closest_point_on_polyline(p: Vector2, pts: Array[Vector3]) -> Array:
	var best := Vector2.ZERO
	var best_seg := 0
	var best_d := INF
	for j: int in pts.size() - 1:
		var a := Vector2(pts[j].x, pts[j].z)
		var b := Vector2(pts[j + 1].x, pts[j + 1].z)
		var seg := b - a
		var len2 := seg.length_squared()
		var t := 0.0 if len2 < 1e-12 else clampf((p - a).dot(seg) / len2, 0.0, 1.0)
		var q := a + seg * t
		if p.distance_to(q) < best_d:
			best_d = p.distance_to(q)
			best = q
			best_seg = j
	return [best, best_seg]


## Entfernt Knoten ohne Kanten und biegt alle Indizes um.
func _remove_isolated() -> void:
	var used := {}
	for e: Edge in edges:
		used[e.a] = true
		used[e.b] = true
	var remap := {}
	var kept: Array[Vector3] = []
	for i: int in nodes.size():
		if used.has(i):
			remap[i] = kept.size()
			kept.append(nodes[i])
	nodes = kept
	for e: Edge in edges:
		e.a = remap[e.a]
		e.b = remap[e.b]


## Klasse [cls] am Knoten [n] eintragen (eindeutig, sortiert).
func _add_class(n: int, cls: int) -> void:
	var arr := node_classes[n]
	if not arr.has(cls):
		arr.append(cls)
		arr.sort()


## Nachbarn des Knotens [n]: Indizes der anderen Knoten je Kante.
func neighbors(n: int) -> Array[int]:
	var out: Array[int] = []
	for e: Edge in edges:
		if e.a == n:
			out.append(e.b)
		elif e.b == n:
			out.append(e.a)
	return out


## Grad des Knotens [n] (Anzahl inzidenter Kanten).
func degree_of(n: int) -> int:
	return neighbors(n).size()


## Indizes aller Kanten der Klasse [cls].
func edges_of(cls: int) -> Array[int]:
	var out: Array[int] = []
	for i: int in edges.size():
		if edges[i].cls == cls:
			out.append(i)
	return out


## Index der Kante, die [p] (xz) am nächsten liegt; -1 wenn keine Kante da.
func nearest_edge(p: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i: int in edges.size():
		var d := polyline_distance(p, edges[i].points)
		if d < best_d:
			best_d = d
			best = i
	return best


## Abstand von [p] zur Polylinie in der xz-Ebene.
static func polyline_distance(p: Vector2, pts: Array[Vector3]) -> float:
	var best := INF
	for j: int in pts.size() - 1:
		var a := Vector2(pts[j].x, pts[j].z)
		var b := Vector2(pts[j + 1].x, pts[j + 1].z)
		var seg := b - a
		var len2 := seg.length_squared()
		var t := 0.0 if len2 < 1e-12 else clampf((p - a).dot(seg) / len2, 0.0, 1.0)
		best = minf(best, p.distance_to(a + seg * t))
	return best


## Kanten der Klasse [cls], deren Steigung das Klassenlimit überschreitet.
func grade_violations(cls: int) -> Array[int]:
	var limit: float = MAX_GRADE[clampi(cls, 0, MAX_GRADE.size() - 1)]
	var out: Array[int] = []
	for i: int in edges_of(cls):
		if _max_grade(edges[i].points) > limit + 1e-6:
			out.append(i)
	return out


## Maximale Steigung einer Polylinie: größtes |dy| / horizontale Länge.
static func _max_grade(pts: Array[Vector3]) -> float:
	var worst := 0.0
	for j: int in pts.size() - 1:
		var dy := absf(pts[j + 1].y - pts[j].y)
		var run := Vector2(pts[j + 1].x - pts[j].x, pts[j + 1].z - pts[j].z).length()
		if run > 1e-6:
			worst = maxf(worst, dy / run)
	return worst
