class_name LaneGaps
extends RefCounted
## Gap to the car ahead along the lane network (counterpart of
## [code]native/rust/src/sim/lane_gaps.rs[/code]). The look-ahead cone of
## [method VehicleDriver.gap_to] misses a leader around curves and at piece changes; along
## the route the queue is always seen.


## Per car the bumper gap to the next car on the same piece, at the start of the next
## piece, or ahead of it at a merge (zipper: the car closer to the merge goes first); INF
## for cars without a [LaneDriver] or without a car ahead. Of two cars at the same spot
## the one with the higher index waits.
static func of(vehicles: Array[Vehicle]) -> PackedFloat32Array:
	var on := {}
	var into := {}
	for j: int in vehicles.size():
		var d := vehicles[j].driver as LaneDriver
		if d != null:
			_add(on, d.piece, Vector2(d.s, j))
			if d.next_piece >= 0:
				_add(into, d.next_piece, Vector2(d.net.pieces[d.piece].length - d.s, j))
	var out := PackedFloat32Array()
	out.resize(vehicles.size())
	out.fill(INF)
	for i: int in vehicles.size():
		var d := vehicles[i].driver as LaneDriver
		if d != null:
			out[i] = _gap(d, i, on, into, vehicles)
	return out


## Two cars on different turn paths can have each other in the look-ahead cone although their
## paths pass side by side; both would wait for good. The one with less of its path left (on a
## tie the lower number) looks past the other. Returns [param gaps], the cone's result, so changed.
static func pass_each_other(
	traffic: VehicleTraffic, pos: Array[Vector2], head: Array[Vector2], gaps: PackedFloat32Array
) -> PackedFloat32Array:
	var out := gaps.duplicate()
	if out.is_empty():
		return out
	var vehicles := traffic.vehicles
	var extra := traffic.obstacle_points()
	var turning: Array[int] = []
	for i: int in vehicles.size():
		var d := vehicles[i].driver as LaneDriver
		if d != null and d.net.pieces[d.piece].kind == LaneNet.Kind.LINK:
			turning.append(i)
	for i: int in turning:
		for j: int in turning:
			if _goes_first(vehicles, i, j, pos, head):
				var best := INF
				for k: int in pos.size():
					if k != i and k != j:
						best = minf(best, VehicleDriver.pair_gap(i, k, pos[i], head[i], pos[k]))
				for o: Vector2 in extra:
					best = minf(best, VehicleDriver.gap_to(pos[i], head[i], o))
				out[i] = best
	return out


static func _goes_first(
	vehicles: Array[Vehicle], i: int, j: int, pos: Array[Vector2], head: Array[Vector2]
) -> bool:
	var a := vehicles[i].driver as LaneDriver
	var b := vehicles[j].driver as LaneDriver
	if a.piece == b.piece or a.next_piece == b.next_piece:
		return false
	if VehicleDriver.gap_to(pos[i], head[i], pos[j]) == INF:
		return false
	if VehicleDriver.gap_to(pos[j], head[j], pos[i]) == INF:
		return false
	var rest := a.net.pieces[a.piece].length - a.s
	var other := b.net.pieces[b.piece].length - b.s
	return rest < other or (rest == other and a.id < b.id)


static func _add(map: Dictionary, key: int, entry: Vector2) -> void:
	if not map.has(key):
		map[key] = []
	(map[key] as Array).append(entry)


static func _gap(
	d: LaneDriver, i: int, on: Dictionary, into: Dictionary, vehicles: Array[Vehicle]
) -> float:
	var best := INF
	for e: Vector2 in on.get(d.piece, []) as Array:
		var j := int(e.y)
		if j != i and (e.x > d.s or (e.x == d.s and j < i)):
			best = minf(best, e.x - d.s)
	if d.next_piece >= 0 and d.next_piece != d.piece:
		var rest := d.net.pieces[d.piece].length - d.s
		for e: Vector2 in on.get(d.next_piece, []) as Array:
			best = minf(best, rest + e.x)
		if rest < VehicleDriver.LEAD_RANGE:
			for e: Vector2 in into.get(d.next_piece, []) as Array:
				var j := int(e.y)
				var other := (vehicles[j].driver as LaneDriver).piece
				if other != d.piece and (e.x < rest or (e.x == rest and j < i)):
					best = minf(best, rest - e.x)
	return best - VehicleDriver.CAR_LENGTH if best < INF else INF
