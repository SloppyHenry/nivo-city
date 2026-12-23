class_name StreetCover
extends RefCounted
## The street surfaces as built, for everything put beside them (Rust `StreetCoverNative`):
## houses, trees, furniture, stands and starts ask here whether they would stand on the
## roadway or the sidewalk. The street bands ([method StreetGraph.band_half]) alone miss
## turning circles, rounded corners and the rims of squares.

const NATIVE := &"StreetCoverNative"

enum Layer { ROAD, WALK, MEDIAN, PLAZA }

## Overlap (m²) up to which a footprint only touches a surface.
const TOUCH := 0.25

## Radius (m) of a trunk, post or bench leg.
const POST := 0.3
## Asks for surfaces far above this height only, so for all of them.
const ANY_HEIGHT := -1.0e4

var _native: RefCounted = null


func _init() -> void:
	if ClassDB.class_exists(NATIVE):
		_native = ClassDB.instantiate(NATIVE) as RefCounted


## All surfaces of [param graph]: roadway, sidewalk with kerb, planted medians.
static func build(graph: StreetGraph, plan: StreetPlanData) -> StreetCover:
	var out := StreetCover.new()
	if out._native == null:
		return out
	var meshes := StreetMesher.build(graph, plan)
	out.add(Layer.ROAD, meshes.asphalt)
	out.add(Layer.WALK, meshes.sidewalk)
	out.add(Layer.WALK, meshes.curb)
	out.add(Layer.MEDIAN, StreetMarkings.build(graph, plan).median)
	return out


func add(layer: Layer, surf: StreetMesher.Surface) -> void:
	if _native != null:
		_native.call(&"add", layer, surf.verts, surf.indices)


## True if there is anything to ask (streets and the library).
func is_ready() -> bool:
	return _native != null and int(_native.call(&"count")) > 0


## The Rust object for other native code; null without the library.
func native() -> RefCounted:
	return _native


## Area (m²) of [param poly] standing at height [param y] on [param layer].
func overlap(layer: Layer, poly: PackedVector2Array, y: float = 0.0) -> float:
	return 0.0 if _native == null else float(_native.call(&"overlap", layer, poly, y))


## Does a footprint stand on the roadway or the sidewalk?
func blocks(poly: PackedVector2Array, y: float = 0.0) -> bool:
	return overlap(Layer.ROAD, poly, y) > TOUCH or overlap(Layer.WALK, poly, y) > TOUCH


## Does [param poly] touch the roadway at any height (areas without a height of their own)?
func on_road_at_all(poly: PackedVector2Array) -> bool:
	return overlap(Layer.ROAD, poly, ANY_HEIGHT) > 0.0


## [param list] without everything that stands on the roadway (trunks and posts of radius
## [constant POST]); roof parts lie too high to count, planted medians are fine.
func keep_off(list: Array[GlbPlacement]) -> Array[GlbPlacement]:
	return list.filter(func(p: GlbPlacement) -> bool: return not on_road(p.transform.origin, POST))


## Does something round (trunk, post) of radius [param r] at [param at] stand on the roadway?
## A planted median lies on the roadway but does not count.
func on_road(at: Vector3, r: float) -> bool:
	if _native == null or not bool(_native.call(&"touches", Layer.ROAD, at, r)):
		return false
	return is_nan(float(_native.call(&"height", Layer.MEDIAN, at)))


func touches(layer: Layer, at: Vector3, r: float) -> bool:
	return _native != null and bool(_native.call(&"touches", layer, at, r))
