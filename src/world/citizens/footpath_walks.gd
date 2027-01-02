class_name FootpathWalks
extends RefCounted
## The sidewalk graph of the city together with its named footpaths: a car-free path with a
## name leads somewhere (the beach bar, the pier), so people walk along it. It starts at the
## sidewalk of the street it leaves; paths without a name only belong to the scenery.

## Nodes along a path (m), and the farthest sidewalk its first node joins (m).
const STEP := 10.0
const REACH := 14.0
## Two path ends this close (m) are one spot; free half width of a path (m).
const SAME := 0.6
const HALF := 0.9


static func build(
	graph: StreetGraph,
	layout: TrafficLayout,
	solids: SolidWorld,
	plan: StreetPlanData,
	houses: FootprintGrid = null
) -> GraphSidewalks:
	var walks := GraphSidewalks.build(graph, layout, solids)
	if houses != null:
		SidewalkHouses.clear(walks, houses)
	if plan != null:
		join(walks, plan.roads)
	walks.no_go = NoGo.areas()
	walks.graph.keep_off(walks.no_go)
	return walks


## Adds the named footpaths of [param roads] to [param walks].
static func join(walks: GraphSidewalks, roads: Array[StreetPlanData.Poly]) -> void:
	var known := walks.graph.nodes.size()
	for road: StreetPlanData.Poly in roads:
		if road.cls == StreetGraph.Class.FOOTPATH and not road.name.is_empty():
			_path(walks, road.points, known)
	walks.graph.drop_lonely()


static func _path(walks: GraphSidewalks, points: Array[Vector3], known: int) -> void:
	var g := walks.graph
	var last := -1
	for p: Vector3 in _marks(points):
		var at := Vector2(p.x, p.z)
		if walks.roads.over(at, at + Vector2(0.1, 0.0), p.y) > 0.0:
			continue
		var id := _same(g, at, known)
		if id < 0:
			id = g.add_node(at, p.y, HALF)
			var side := _sidewalk(walks, at, p.y, known) if last < 0 else -1
			if side >= 0:
				g.connect_nodes(side, id)
		if last >= 0:
			g.connect_nodes(last, id)
		last = id


## Points every [constant STEP] m along the line.
static func _marks(points: Array[Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i: int in points.size() - 1:
		var n := maxi(1, ceili(points[i].distance_to(points[i + 1]) / STEP))
		for j: int in n:
			out.append(points[i].lerp(points[i + 1], float(j) / n))
	if not points.is_empty():
		out.append(points[points.size() - 1])
	return out


## A node of another footpath at [param at]; -1 if there is none.
static func _same(g: SidewalkGraph, at: Vector2, known: int) -> int:
	for i: int in range(known, g.nodes.size()):
		if g.nodes[i].distance_to(at) < SAME:
			return i
	return -1


## The nearest sidewalk node reached from [param at] without crossing a roadway; -1 if none.
static func _sidewalk(walks: GraphSidewalks, at: Vector2, y: float, known: int) -> int:
	var best := -1
	var best_d := REACH
	for i: int in known:
		var d := walks.graph.nodes[i].distance_to(at)
		if d < best_d and walks.roads.over(at, walks.graph.nodes[i], y) <= 0.1:
			best = i
			best_d = d
	return best
