class_name CarGaps
extends RefCounted
## Lücke jedes Autos zum Fahrzeug vor ihm ([method VehicleDriver.gap_to]) für alle auf
## einmal: in Rust ([code]CarGapsNative[/code] aus [code]native/[/code]), sonst GDScript.

const NATIVE := &"CarGapsNative"

## Zum Vergleichen in Tests und Messungen abschaltbar.
static var enabled := true
static var _available := ClassDB.class_exists(NATIVE)


static func active() -> bool:
	return enabled and _available


## Je Auto (Lage [param pos], Blick [param head]) die Lücke zu anderen Autos und zu
## [param extra] (Spielerautos); INF ohne.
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
				best = minf(best, VehicleDriver.gap_to(pos[i], head[i], pos[j]))
		for o: Vector2 in extra:
			best = minf(best, VehicleDriver.gap_to(pos[i], head[i], o))
		out[i] = best
	return out
