class_name NodeGrid
extends RefCounted
## Grid for [method StreetGraph._node_for]: finds the first node within
## [constant StreetGraph.NODE_MERGE_M] instead of checking all nodes linearly.

var _cells: Dictionary = {}


## Smallest node index near [p] on the same level, otherwise -1.
func find(p: Vector3, node_pos: Array[Vector3]) -> int:
	var r := StreetGraph.NODE_MERGE_M
	var cx := floori(p.x / r)
	var cz := floori(p.z / r)
	var best := -1
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			for k: int in _cells.get(Vector2i(cx + dx, cz + dz), []):
				if best != -1 and k > best:
					continue
				var d := node_pos[k] - p
				var level_ok := absf(d.y) <= GraphGeometry.LEVEL_GAP
				if level_ok and d.x * d.x + d.z * d.z < r * r:
					best = k
	return best


## Enters node [k] at the spot [p].
func add(k: int, p: Vector3) -> void:
	var key := Vector2i(
		floori(p.x / StreetGraph.NODE_MERGE_M), floori(p.z / StreetGraph.NODE_MERGE_M)
	)
	if not _cells.has(key):
		_cells[key] = []
	_cells[key].append(k)
