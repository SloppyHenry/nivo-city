class_name CarGaps
extends RefCounted
## Gap of every car to the vehicle ahead ([method VehicleDriver.gap_to]) for all at
## once: in Rust ([code]CarGapsNative[/code] from [code]native/[/code]), otherwise GDScript.

const NATIVE := &"CarGapsNative"

## Can be switched off for comparisons in tests and benchmarks.
static var enabled := true
static var _available := ClassDB.class_exists(NATIVE)


static func active() -> bool:
	return enabled and _available


## Per car (position [param pos], facing [param head]) the gap to other cars and to
## [param extra] (player cars); INF if none.
static func all(
	pos: PackedVector2Array, head: PackedVector2Array, extra: PackedVector2Array
) -> PackedFloat32Array:
	if active():
		var args := [VehicleDriver.LEAD_RANGE, VehicleDriver.LEAD_WIDTH, VehicleDriver.CAR_LENGTH]
		return ClassDB.class_call_static(
			NATIVE, &"gaps", pos, head, extra, args[0], args[1], args[2]
		)
	var out := PackedFloat32Array()
	out.resize(pos.size())
	for i: int in pos.size():
		var best := INF
		for j: int in pos.size():
			if j != i:
				best = minf(best, VehicleDriver.pair_gap(i, j, pos[i], head[i], pos[j]))
		for o: Vector2 in extra:
			best = minf(best, VehicleDriver.gap_to(pos[i], head[i], o))
		out[i] = best
	return out
