class_name Forecourts
extends RefCounted
## Paved forecourt of buildings placed by hand: slabs from the entrance facade to the sidewalk
## ([CityGround] draws them and keeps the grass off), no plants or furniture on it, and an open
## view of the entrance across the sidewalk. Pure data.

## Model key -> {depth: from the facade to the sidewalk, view: width of the open view,
## view_depth: how far it reaches} in m.
const COURTS: Dictionary[String, Dictionary] = {
	"freizeit/xxl_kino": {"depth": 8.7, "view": 26.0, "view_depth": 15.0},
}


## Outlines of the forecourts of [param houses] in world xz.
static func of(houses: Array[GlbPlacement]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for p: GlbPlacement in houses:
		var key := p.group + "/" + p.model
		if COURTS.has(key):
			var body := BuildingAssets.rect(key)
			out.append(_front(p, body.position.x, body.size.x, COURTS[key]["depth"]))
	return out


## [param list] without what stands on a forecourt or in the view of an entrance.
static func keep_off(list: Array[GlbPlacement], houses: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var free := of(houses)
	for p: GlbPlacement in houses:
		var court: Dictionary = COURTS.get(p.group + "/" + p.model, {})
		if not court.is_empty():
			var wide: float = court["view"]
			free.append(_front(p, -wide * 0.5, wide, court["view_depth"]))
	if free.is_empty():
		return list
	return list.filter(
		func(p: GlbPlacement) -> bool:
			var at := Vector2(p.transform.origin.x, p.transform.origin.z)
			return not free.any(
				func(poly: PackedVector2Array) -> bool:
					return Geometry2D.is_point_in_polygon(at, poly)
			)
	)


## Strip of [param deep] m in front of the entrance facade (z = 0, front = −Z) of [param p].
static func _front(p: GlbPlacement, left: float, wide: float, deep: float) -> PackedVector2Array:
	return BuildingOverrides.footprint_of(p.transform, Rect2(left, -deep, wide, deep))
