class_name JunctionGateRust
extends RefCounted
## Bridge to the Rust version of the crossing search in [method JunctionGate.build]
## (class [code]JunctionGateNative[/code] from [code]native/[/code]), bit-identical.
## Without the native library [method active] reports false.

const NATIVE := &"JunctionGateNative"

## Can be switched off for comparisons in tests and benchmarks.
static var enabled := true
static var _available := ClassDB.class_exists(NATIVE)


## Is the Rust version loaded and enabled?
static func active() -> bool:
	return enabled and _available


## Turn path -> crossing turn paths for the paths [links] (indices in
## [code]net.pieces[/code]) with their cluster [groups].
static func conflicts(
	net: LaneNet, links: PackedInt32Array, groups: PackedInt32Array
) -> Dictionary:
	var points: Array[PackedVector3Array] = []
	var src := PackedInt32Array()
	var next0 := PackedInt32Array()
	for i: int in links:
		var p := net.pieces[i]
		points.append(p.points)
		src.append(p.src)
		next0.append(p.next[0] if p.next.size() > 0 else -1)
	var hits: Array = ClassDB.class_call_static(NATIVE, &"conflicts", points, src, next0, groups)
	var out := {}
	for k: int in links.size():
		var mapped := PackedInt32Array()
		for h: int in hits[k] as PackedInt32Array:
			mapped.append(links[h])
		out[links[k]] = mapped
	return out
