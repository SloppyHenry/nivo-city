class_name DriveRoute
extends RefCounted
## Route for the drive test ([code]drive_driver.gd[/code]): waypoints along the lanes the
## router would choose, starting at AI car [param index]. The cars drive in Rust
## ([NativeDriver] has no lane piece), so the start piece comes from
## [method VehicleTraffic.lane_state], which works for Rust and [LaneDriver] alike.
## Parameters are untyped Objects: the driver runs with -s before the autoloads.

## Waypoints are at least this far apart (m).
const STEP_M := 10.0


## Waypoints (xz) for about [param metres] m; [param life] is the [CityLife].
static func plan(life: Object, index: int, metres: float) -> Array[Vector2]:
	var traffic: Object = life.get("vehicles")
	var router: Object = life.get("router")
	var pieces: Array = life.get("lanes").get("pieces")
	var goal: int = router.get("goals")[0]
	var dist: PackedFloat32Array = router.call("distances", goal)
	var piece := int(traffic.call("lane_state", index)[0])
	var out: Array[Vector2] = []
	var total := 0.0
	while total < metres:
		for q: Vector3 in pieces[piece].get("points") as PackedVector3Array:
			var v := Vector2(q.x, q.z)
			if out.is_empty() or out[-1].distance_to(v) >= STEP_M:
				out.append(v)
		total += float(pieces[piece].get("length"))
		var nxt: PackedInt32Array = pieces[piece].get("next")
		if nxt.is_empty():
			break
		piece = _nearest(nxt, dist)
	return out


## The successor closest to the goal.
static func _nearest(nxt: PackedInt32Array, dist: PackedFloat32Array) -> int:
	var best: int = nxt[0]
	for o: int in nxt:
		if dist[o] < dist[best]:
			best = o
	return best
