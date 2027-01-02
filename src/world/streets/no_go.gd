class_name NoGo
extends RefCounted
## No-go areas of the played map for traffic and pedestrians: streets and sidewalks that
## run through one are left out of the lane net and the sidewalk graph, so nothing drives,
## walks or appears there. The geometry is asked in Rust ([code]NoGoNative[/code]).

const NATIVE := &"NoGoNative"


## Polygons of the no-go areas of the played map.
static func areas() -> Array[PackedVector2Array]:
	return MapPlaces.blocked_on(MapSource.LEGACY_PLAN)


## True if [param line] enters one of [param polys]; false without the native library.
static func crosses(line: PackedVector2Array, polys: Array[PackedVector2Array]) -> bool:
	if polys.is_empty() or not ClassDB.class_exists(NATIVE):
		return false
	return ClassDB.class_call_static(NATIVE, &"line_blocked", line, polys)
