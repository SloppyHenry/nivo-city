class_name InteriorSliceRust
extends RefCounted
## Bridge to the Rust version of the floor cut in [InteriorMesh] (class
## [code]InteriorSliceNative[/code] from [code]native/[/code]), bit-identical.
## Without the native library [method active] reports false.

const NATIVE := &"InteriorSliceNative"

## Can be switched off for comparisons in tests and benchmarks.
static var enabled := true
static var _available := ClassDB.class_exists(NATIVE)


## Is the Rust version loaded and enabled?
static func active() -> bool:
	return enabled and _available


## Surface arrays with the triangles touching the band [lo]..[hi]; empty if none.
static func slice(arrays: Array, lo: float, hi: float) -> Array:
	return ClassDB.class_call_static(NATIVE, &"slice", arrays, lo, hi)


## Surface arrays cut off at height [param top]; whole without the native library.
static func below(arrays: Array, top: float) -> Array:
	if not _available:
		return arrays
	return ClassDB.class_call_static(NATIVE, &"below", arrays, top)


## [param arrays] without the triangles whose middle lies in [param box], except on the ground
## [param spare] (xz); unchanged without the native library.
static func clear(arrays: Array, box: AABB, spare := Rect2()) -> Array:
	if not _available:
		return arrays
	return ClassDB.class_call_static(NATIVE, &"clear", arrays, box.position, box.end, spare)
