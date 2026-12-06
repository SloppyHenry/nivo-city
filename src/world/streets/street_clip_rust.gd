class_name StreetClipRust
extends RefCounted
## Bridge to the Rust version of [StreetClip] (class [code]StreetClipNative[/code]
## from [code]native/[/code]). Gives bit-identical results, just faster.
## If the native library is missing (e.g. a platform without a build),
## [method active] reports false and [StreetClip] computes in GDScript itself.

const NATIVE := &"StreetClipNative"

## Can be switched off for comparisons in tests and benchmarks.
static var enabled := true
static var _available := ClassDB.class_exists(NATIVE)


## Is the Rust version loaded and enabled?
static func active() -> bool:
	return enabled and _available


## Rust version of [method StreetClip.layered].
static func layered(surfs: Array, tris: Array, ys: PackedFloat32Array) -> StreetMesher.Surface:
	var verts: Array[PackedVector3Array] = []
	var indices: Array[PackedInt32Array] = []
	for surf: StreetMesher.Surface in surfs:
		verts.append(surf.verts)
		indices.append(surf.indices)
	return _wrap(ClassDB.class_call_static(NATIVE, &"layered", verts, indices, tris, ys))


## Rust version of [method StreetClip.clip_surface].
static func clip_surface(
	surf: StreetMesher.Surface, tris: Array, ys: PackedFloat32Array
) -> StreetMesher.Surface:
	return _wrap(
		ClassDB.class_call_static(NATIVE, &"clip_surface", surf.verts, surf.indices, tris, ys)
	)


static func _wrap(res: Array) -> StreetMesher.Surface:
	var out := StreetMesher.Surface.new()
	out.verts = res[0]
	out.uvs = res[1]
	out.indices = res[2]
	out.tris = out.indices.size() / 3
	return out
