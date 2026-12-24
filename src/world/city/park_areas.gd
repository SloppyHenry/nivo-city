class_name ParkAreas
extends RefCounted
## Named areas of a map that are parks: what of them can be planted, and which houses go.

const NAMES: Array[String] = ["STADTPARK"]
## Buildings that only fill the inside of a block; the houses along a street stay.
const BACK_GROUP := "hinterhoefe"


## What the blocks cover of the parks. The block's own name does not count: a block that
## reaches past the park is named after its middle.
static func of(plan: StreetPlanData, blocks: Array[BlockFinder.Block]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for area: String in NAMES:
		var rect := ParkPlanner.area_rect(plan, area)
		for b: BlockFinder.Block in blocks:
			if not b.outer and not rect.is_empty():
				out.append_array(Geometry2D.intersect_polygons(b.polygon, rect))
	return out


static func touches(parks: Array[PackedVector2Array], foot: PackedVector2Array) -> bool:
	return parks.any(
		func(park: PackedVector2Array) -> bool:
			return not Geometry2D.intersect_polygons(park, foot).is_empty()
	)


## [param houses] without the back houses whose middle lies in a park.
static func clear(plan: StreetPlanData, houses: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var areas := NAMES.map(
		func(n: String) -> PackedVector2Array: return ParkPlanner.area_rect(plan, n)
	)
	return houses.filter(func(p: GlbPlacement) -> bool: return not _is_back_house(p, areas))


static func _is_back_house(p: GlbPlacement, areas: Array) -> bool:
	if p.group != BACK_GROUP:
		return false
	var middle := Vector2.ZERO
	for v: Vector2 in p.footprint:
		middle += v / p.footprint.size()
	return areas.any(
		func(a: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(middle, a)
	)
