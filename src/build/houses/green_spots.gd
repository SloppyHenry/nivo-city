class_name GreenSpots
extends RefCounted
## Whether a plant or a piece of furniture may stand at a point ([GreenTool]). Pure.

## Distance to the street band (m).
const MARGIN := 1.5


static func is_free(
	p: Vector2, blocked: Array[PackedVector2Array], bands: Array[BuildingSnap.Band]
) -> bool:
	if not bands.is_empty():
		var n := BuildingSnap.nearest(p, bands)
		if float(n["dist"]) - bands[int(n["index"])].half < MARGIN:
			return false
	return outside(p, blocked)


static func outside(p: Vector2, blocked: Array[PackedVector2Array]) -> bool:
	for poly: PackedVector2Array in blocked:
		if Geometry2D.is_point_in_polygon(p, poly):
			return false
	return true


static func too_close(p: Vector2, have: Array[Vector2], gap: float) -> bool:
	for v: Vector2 in have:
		if v.distance_squared_to(p) < gap * gap:
			return true
	return false
