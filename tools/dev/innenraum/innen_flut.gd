extends RefCounted
## Flood fill with the real indoor movement ([InteriorBody] or another script with the same
## `move`): which spots of an interior can be reached on foot from the entrances.

const DIRS: Array[Vector3] = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
## Height bands per metre that tell cells apart.
const BANDS := 4.0

## Reached cells: key -> position of the feet.
var cells: Dictionary = {}
## Key -> key of the cell it was reached from.
var parents: Dictionary = {}
## Give up after so many cells.
var limit := 60000
var full := false
var grid := 0.125
var _body: Object = null


func _init(p_grid := 0.125, body: Object = null) -> void:
	grid = p_grid
	_body = body if body != null else InteriorBody as Object


## Fills from [param starts]; [param box] tells if a spot still belongs to the interior.
func fill(space: PhysicsDirectSpaceState3D, starts: Array[Vector3], box: Callable) -> void:
	var open: Array[Vector3] = []
	for s: Vector3 in starts:
		cells[key(s)] = s
		open.append(s)
	var head := 0
	while head < open.size():
		if open.size() >= limit:
			full = true
			return
		var p := open[head]
		head += 1
		for d: Vector3 in DIRS:
			var q: Vector3 = _body.call(&"move", space, p, p + d * grid)
			var k := key(q)
			if cells.has(k) or not box.call(q):
				continue
			cells[k] = q
			parents[k] = key(p)
			open.append(q)


## Highest floor above [param y].
func top(y: float) -> float:
	var out := 0.0
	for p: Vector3 in cells.values():
		out = maxf(out, p.y - y)
	return out


## Way from the start to cell [param k].
func path(k: Vector3i) -> Array[Vector3]:
	var out: Array[Vector3] = [cells[k]]
	while parents.has(k):
		k = parents[k]
		out.append(cells[k])
	out.reverse()
	return out


func key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x / grid), roundi(p.y * BANDS), roundi(p.z / grid))
