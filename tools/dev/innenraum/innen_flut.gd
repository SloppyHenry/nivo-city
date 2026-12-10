extends RefCounted
## Flood fill with the real indoor movement ([InteriorBody]): how much of an
## interior is reachable from the entrance, and how high (stairs).

const STEP := 0.125
const LIMIT := 30000


## {"zellen": reachable cells, "hoehe": highest floor above the start (m)}.
static func fill(space: PhysicsDirectSpaceState3D, start: Vector3, box: Callable) -> Dictionary:
	var seen := {_key(start): true}
	var open: Array[Vector3] = [start]
	var top := start.y
	var head := 0
	while head < open.size() and open.size() < LIMIT:
		var p := open[head]
		head += 1
		for d: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var q := InteriorBody.move(space, p, p + d * STEP)
			if Vector2(q.x - p.x, q.z - p.z).length() < STEP * 0.8 or not box.call(q):
				continue
			if not seen.has(_key(q)):
				seen[_key(q)] = true
				open.append(q)
				top = maxf(top, q.y)
	return {"zellen": open.size(), "hoehe": top - start.y}


static func _key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x / STEP), roundi(p.y * 2.0), roundi(p.z / STEP))
