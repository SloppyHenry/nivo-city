class_name LandscapeKeep
extends RefCounted
## What the landscape generator must keep: one byte per terrain cell, 1 = street,
## 2 = house (footprint), and the center of the town core (middle of the street network).

const ROAD := 1
const HOUSE := 2


## Mask over the cells of [param f]: streets of [param plan], footprints of [param houses].
static func mask(
	f: HeightField, plan: StreetPlanData, houses: Array[GlbPlacement]
) -> PackedByteArray:
	var m := TerrainBrush.road_mask(f, plan)
	for p: GlbPlacement in houses:
		if p.footprint.size() < 3:
			continue
		var box := Rect2(p.footprint[0], Vector2.ZERO)
		for q: Vector2 in p.footprint:
			box = box.expand(q)
		var lo := f.cell_of(box.position.x, box.position.y)
		var hi := f.cell_of(box.end.x, box.end.y)
		for iz: int in range(maxi(lo.y, 0), mini(hi.y + 1, f.rows)):
			for ix: int in range(maxi(lo.x, 0), mini(hi.x + 1, f.cols)):
				m[iz * f.cols + ix] |= HOUSE
	return m


## Middle of the streets (bounding box); the middle of the map without streets.
static func center(f: HeightField, plan: StreetPlanData) -> Vector2:
	if plan == null or plan.roads.is_empty():
		return f.area().get_center()
	var p0: Vector3 = plan.roads[0].points[0]
	var box := Rect2(Vector2(p0.x, p0.z), Vector2.ZERO)
	for r: StreetPlanData.Poly in plan.roads:
		for p: Vector3 in r.points:
			box = box.expand(Vector2(p.x, p.z))
	return box.get_center()
