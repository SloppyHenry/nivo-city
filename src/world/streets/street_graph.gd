class_name StreetGraph
extends RefCounted
## Planar street graph: nodes = junctions and ends, edges =
## polylines with a class. Pure data, no nodes. Class enum and tables
## (widths, grade limits) from `docs/tech/STREET_NETWORK_TEMPLATE.md`.

## Street classes, index = enum value.
enum Class {
	MAIN,
	BOULEVARD,
	COLLECTOR,
	GRID,
	RESIDENTIAL,
	LANE,
	FOOTPATH,
	GRAVEL,
	FOREST,
	HIGHWAY,
	RAMP,
	STAIRS
}

## Total roadway width per class (from the template's table). HIGHWAY:
## 2 × 2 lanes of 3.75 m, 2 m median, 3.5 m hard shoulder each.
## RAMP: on/off ramp, 2 lanes without sidewalk.
const ROAD_WIDTH: Array[float] = [16.0, 22.0, 9.0, 8.0, 6.0, 4.5, 3.0, 3.5, 2.0, 24.0, 8.0, 3.0]
## Gehwegbreite je Seite je Klasse.
const SIDEWALK_WIDTH: Array[float] = [8.0, 5.0, 3.0, 3.0, 1.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
## Maximum grade per class, table in [StreetGrades].
const MAX_GRADE: Array[float] = StreetGrades.MAX_GRADE

## Classes cars drive on (RESIDENTIAL/LANE not yet).
const CAR_CLASSES: Array[int] = [
	Class.MAIN, Class.BOULEVARD, Class.COLLECTOR, Class.GRID, Class.HIGHWAY, Class.RAMP
]
## Im Graphen: Autoklassen plus Gassen (gebaut, Blockgrenze; Autos ab E10).
const GRAPH_CLASSES: Array[int] = [0, 1, 2, 3, 9, 10, Class.LANE]

## Tolerance for node merging in meters.
const NODE_MERGE_M: float = 1.0


## One edge: nodes [a] and [b], class [cls], polyline including ends.
class Edge:
	extends RefCounted
	## Erster Knoten-Index.
	var a: int = -1
	## Zweiter Knoten-Index.
	var b: int = -1
	## Class from [enum Class].
	var cls: int = Class.GRID
	## Points as Vector3; first/last are the node positions.
	var points: Array[Vector3] = []


## Node positions (Vector3); all edge arms of a node share its y.
var nodes: Array[Vector3] = []
## Kanten.
var edges: Array[Edge] = []
## Klassen je Knoten (sortiert, eindeutig).
var node_classes: Array[PackedInt32Array] = []
## Turnaround nodes (node index -> true), set by [StreetNormalizer].
var cul_nodes: Dictionary = {}
## Intended ends (node index -> "platz" or "tor"): at square edges or
## gates and turnarounds per plan; the check doesn't report them as loose.
var anchored_ends: Dictionary = {}
## Stops marked in the map ([member StreetPlanData.stops]).
var stops: Array[Dictionary] = []
## Cache of the junction areas ([StreetJunction]); empty = invalid.
var junction_cache: Dictionary = {}
## Node pairs of the edges (duplicates while building).
var _pairs: Dictionary = {}


## Roadway half of the class ( half width ).
static func road_half(cls: int) -> float:
	return ROAD_WIDTH[clampi(cls, 0, ROAD_WIDTH.size() - 1)] * 0.5


## Street plus sidewalk per side: half the claimed width from the center line.
static func band_half(cls: int) -> float:
	var c := clampi(cls, 0, ROAD_WIDTH.size() - 1)
	return ROAD_WIDTH[c] * 0.5 + SIDEWALK_WIDTH[c]


## Builds the street graph from the plan: only [GRAPH_CLASSES] (RESIDENTIAL
## not yet, FOOTPATH never; LANE without cars). Polylines split at crossings/touches
## (0.5 m) and kinks, nodes closer than 1 m merged. Loose ends and
## unconnected parts stay as drawn (the check reports them).
static func build(plan: StreetPlanData) -> StreetGraph:
	var polys: Array = []
	for road: StreetPlanData.Poly in plan.roads:
		if not GRAPH_CLASSES.has(road.cls):
			continue
		polys.append({"cls": road.cls, "points": road.points})
	var clipped := StreetPlazas.clip_roads(polys, plan)
	var graph := build_from_polys(clipped)
	graph.compact()
	var rims := StreetPlazas.rim_points(clipped, plan)
	StreetPlazaEnds.mark(graph, rims, plan)
	StreetNormalizer.apply(graph, plan)
	StreetPlazaEnds.mark(graph, rims, plan)
	graph.stops = plan.stops
	return graph


## Builds the graph from raw polylines (tests): array of dictionaries
## {"cls": int, "points": Array[Vector3]}.
static func build_from_polys(polys: Array) -> StreetGraph:
	var graph := StreetGraph.new()
	var split := GraphGeometry.split_polylines(polys)
	var assignment := _cluster_nodes(split, graph)
	for i: int in split.size():
		graph._add_edge(split[i], assignment[i])
	graph._finish()
	return graph


## Assigns every polyline point to a node (cluster within 1 m) and
## writes the node positions to [graph.nodes]. Returns: array of
## Array[int], same index as [polys] (node index per point).
static func _cluster_nodes(polys: Array, graph: StreetGraph) -> Array:
	var node_pos: Array[Vector3] = []
	var node_sum: Array[Vector3] = []
	var node_count: Array[int] = []
	var assignment: Array = []
	var grid := NodeGrid.new()
	for i: int in polys.size():
		var pts: Array = polys[i]["points"]
		var row: Array[int] = []
		for p: Vector3 in pts:
			row.append(_node_for(p, node_pos, node_sum, node_count, grid))
		assignment.append(row)
	for k: int in node_pos.size():
		if node_count[k] > 0:
			node_pos[k] = node_sum[k] / float(node_count[k])
	graph.nodes = node_pos
	return assignment


## Node index for [p]: nearest existing node within 1 m on the same
## level, otherwise new.
static func _node_for(
	p: Vector3,
	node_pos: Array[Vector3],
	node_sum: Array[Vector3],
	node_count: Array[int],
	grid: NodeGrid
) -> int:
	var k := grid.find(p, node_pos)
	if k >= 0:
		node_sum[k] += p
		node_count[k] += 1
		return k
	node_pos.append(p)
	node_sum.append(p)
	node_count.append(1)
	grid.add(node_pos.size() - 1, p)
	return node_pos.size() - 1


## Hooks in a split polyline as an edge (node ends, duplicates removed).
## [row] is the node assignment of the polyline (same index as its points).
func _add_edge(p: Dictionary, row: Array) -> void:
	var pts: Array = p["points"]
	var a: int = row[0]
	var b: int = row[row.size() - 1]
	if a == b:
		return
	var pair := Vector2i(mini(a, b), maxi(a, b))
	if _pairs.has(pair):
		return
	_pairs[pair] = true
	var edge := Edge.new()
	edge.a = a
	edge.b = b
	edge.cls = int(p["cls"])
	edge.points = pts.duplicate()
	edge.points[0] = nodes[a]
	edge.points[edge.points.size() - 1] = nodes[b]
	edges.append(edge)


## Removes nodes without edges and recomputes classes/cleanup.
func compact() -> void:
	_remove_isolated()
	_finish()


## Degree per node and classes per node after hooking in all edges.
func _finish() -> void:
	junction_cache = {}
	node_classes.clear()
	for i: int in nodes.size():
		node_classes.append(PackedInt32Array())
	for e: Edge in edges:
		e.points = GraphGeometry.clean_points(e.points)
		_add_class(e.a, e.cls)
		_add_class(e.b, e.cls)


## Nearest point on the polyline to [p]: [Vector2, segment index].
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


## Removes nodes without edges and remaps all indices.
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


## Neighbors of node [n]: indices of the other nodes per edge.
func neighbors(n: int) -> Array[int]:
	var out: Array[int] = []
	for e: Edge in edges:
		if e.a == n:
			out.append(e.b)
		elif e.b == n:
			out.append(e.a)
	return out


## Degree of node [n] (number of incident edges).
func degree_of(n: int) -> int:
	return neighbors(n).size()


## Indices of all edges of class [cls].
func edges_of(cls: int) -> Array[int]:
	var out: Array[int] = []
	for i: int in edges.size():
		if edges[i].cls == cls:
			out.append(i)
	return out


## Index of the edge closest to [p] (xz); -1 if there is no edge.
func nearest_edge(p: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i: int in edges.size():
		var d := polyline_distance(p, edges[i].points)
		if d < best_d:
			best_d = d
			best = i
	return best


## Distance from [p] to the polyline in the xz plane.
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


## Edges of class [cls] whose grade exceeds the class limit
## ([limits] per class, default table; Kronhöhe uses the limits from the plan).
func grade_violations(cls: int, limits: Array[float] = MAX_GRADE) -> Array[int]:
	return StreetGrades.violations(self, cls, limits)
