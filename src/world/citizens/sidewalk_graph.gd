class_name SidewalkGraph
extends RefCounted
## Sidewalk graph for pedestrians: pure geometry, no nodes.
##
## The nodes are [Vector2]s in the xz plane; built by
## [GraphSidewalks]. The crossing index belonging to an edge is stored in
## [code]_crossings[/code] (key [code]a * KEY_BASE + b[/code]
## with a < b).

const KEY_BASE: int = 100000

## Node points of the footpaths.
var nodes: Array[Vector2] = []
## Adjacency: entry i is the [Array[int]] of node i's neighbors.
var neighbors: Array = []
## Curb height at which the figures stand.
var sidewalk_y: float = 0.0
## Per node: height of the street surface there (slopes) and the free half width of the
## sidewalk (m); 0 where unknown.
var heights := PackedFloat32Array()
var room := PackedFloat32Array()
## Roadways, six numbers per piece ([method RoadCover.data]); empty where unknown.
var roads := PackedFloat32Array()
## Crossing index per edge, key as described above.
var _crossings: Dictionary = {}


## Key for edge a-b with a < b.
static func _key(a: int, b: int) -> int:
	var lo: int = mini(a, b)
	var hi: int = maxi(a, b)
	return lo * KEY_BASE + hi


## Adds a node and returns its index.
func _add_node(point: Vector2, height: float = 0.0, half: float = 0.0) -> int:
	nodes.append(point)
	neighbors.append([] as Array[int])
	heights.append(height)
	room.append(half)
	return nodes.size() - 1


## Creates a node from outside ([GraphSidewalks]) with street height and sidewalk half width.
func add_node(point: Vector2, height: float = 0.0, half: float = 0.0) -> int:
	return _add_node(point, height, half)


## Registers edge a-b as crossing [k] (connects both nodes).
func set_crossing(a: int, b: int, k: int) -> void:
	_link(a, b)
	_crossings[_key(a, b)] = k


## Index of the node closest to [point]; -1 beyond [limit].
func _nearest(point: Vector2, limit: float) -> int:
	var best: int = -1
	var best_dist: float = limit * limit
	for i: int in nodes.size():
		var d: float = nodes[i].distance_squared_to(point)
		if d < best_dist:
			best_dist = d
			best = i
	return best


## Index of the node nearest to [point].
func nearest_node(point: Vector2) -> int:
	return _nearest(point, INF)


## Connects two nodes both ways if the edge is missing.
func _link(a: int, b: int) -> void:
	if a == b:
		return
	if not neighbors[a].has(b):
		(neighbors[a] as Array[int]).append(b)
	if not neighbors[b].has(a):
		(neighbors[b] as Array[int]).append(a)


## Connects two nodes both ways (public variant of [method]_link).
func connect_nodes(a: int, b: int) -> void:
	_link(a, b)


## Takes away every stretch through one of the [param areas] ([NoGo]) and the nodes
## nobody can reach then.
func keep_off(areas: Array[PackedVector2Array]) -> void:
	if areas.is_empty():
		return
	for a: int in nodes.size():
		for b: int in (neighbors[a] as Array[int]).duplicate():
			if a < b and NoGo.crosses(PackedVector2Array([nodes[a], nodes[b]]), areas):
				unlink(a, b)
				_crossings.erase(_key(a, b))
	drop_lonely()


## Takes the link between two nodes away.
func unlink(a: int, b: int) -> void:
	(neighbors[a] as Array[int]).erase(b)
	(neighbors[b] as Array[int]).erase(a)


## Removes nodes without any neighbor and renumbers the rest: nobody could walk on from there.
func drop_lonely() -> void:
	var fresh := PackedInt32Array()
	fresh.resize(nodes.size())
	var kept := 0
	for i: int in nodes.size():
		fresh[i] = -1 if (neighbors[i] as Array).is_empty() else kept
		if fresh[i] < 0:
			continue
		nodes[kept] = nodes[i]
		neighbors[kept] = neighbors[i]
		heights[kept] = heights[i]
		room[kept] = room[i]
		kept += 1
	if kept == nodes.size():
		return
	nodes.resize(kept)
	neighbors.resize(kept)
	heights.resize(kept)
	room.resize(kept)
	for list: Array[int] in neighbors:
		for j: int in list.size():
			list[j] = fresh[list[j]]
	var crossings := {}
	for key: int in _crossings:
		@warning_ignore("integer_division")
		var a: int = fresh[key / KEY_BASE]
		crossings[_key(a, fresh[key % KEY_BASE])] = _crossings[key]
	_crossings = crossings


## Crossing index of edge a-b, or -1 if there is no crossing on the edge.
func crossing_between(a: int, b: int) -> int:
	var index: Variant = _crossings.get(_key(a, b), -1)
	if index is int:
		return index as int
	return -1


## Length of edge a-b.
func edge_length(a: int, b: int) -> float:
	return nodes[a].distance_to(nodes[b])


## Random neighbor of [current]; [previous] is only chosen if there is
## no alternative. Neighbors with a crossing get the same weight.
func pick_next(current: int, previous: int, rng: RandomNumberGenerator) -> int:
	var options: Array[int] = []
	for n: int in neighbors[current]:
		if n != previous:
			options.append(n)
	if options.is_empty():
		if neighbors[current].is_empty():
			return current
		return previous
	return options[rng.randi_range(0, options.size() - 1)]
