class_name StreetHeightRust
extends RefCounted
## Bridge to the Rust version of [method StreetCluster.height_at] (class
## [code]StreetHeightNative[/code] from [code]native/[/code]), for many points
## at once and bit-identical. Without the native library [method active] reports false.

const NATIVE := &"StreetHeightNative"

## Can be switched off for comparisons in tests and benchmarks.
static var enabled := true
static var _available := ClassDB.class_exists(NATIVE)


## Is the Rust version loaded and enabled?
static func active() -> bool:
	return enabled and _available


## Height per point from [pts] on the area of cluster [cl].
static func heights_at(
	graph: StreetGraph, cl: StreetJunction.Cluster, pts: PackedVector2Array
) -> PackedFloat64Array:
	var lines: Array[PackedVector3Array] = []
	for i: int in cl.edges:
		lines.append(PackedVector3Array(graph.edges[i].points))
	return ClassDB.class_call_static(NATIVE, &"heights_at", lines, pts)
