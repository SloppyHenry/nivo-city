class_name HouseGround
extends RefCounted
## Which house stands at a place and what the houses around it have on the ground
## ([method GlbPlacement.outlines]), for [HouseCells]. The cells know a house by its middle;
## large ones reach far beyond, so they are kept here as well.

var _large: Array[GlbPlacement] = []


func add(p: GlbPlacement) -> void:
	if not BuildingOutline.of(p.group + "/" + p.model).is_empty():
		_large.append(p)


func remove(p: GlbPlacement) -> void:
	_large.erase(p)


## The one of [param near] or the large houses that stands at [param pos], or null.
func house_at(near: Array[GlbPlacement], pos: Vector2, gone: Callable) -> GlbPlacement:
	for p: GlbPlacement in _with_large(near, pos, 0.0, gone):
		for part: PackedVector2Array in p.outlines():
			if Geometry2D.is_point_in_polygon(pos, part):
				return p
	return null


## Outlines of [param near] and of the large houses within [param r] of [param pos], without
## those of [param but].
func outlines(
	near: Array[GlbPlacement], pos: Vector2, r: float, gone: Callable, but: Array
) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for p: GlbPlacement in _with_large(near, pos, r, gone):
		if not but.has(p):
			out.append_array(p.outlines())
	return out


func _with_large(
	near: Array[GlbPlacement], pos: Vector2, r: float, gone: Callable
) -> Array[GlbPlacement]:
	var out := near
	for p: GlbPlacement in _large:
		if p.footprint.size() < 3 or out.has(p) or gone.call(p):
			continue
		if GlbPlacement.bounds(p.footprint).grow(r).has_point(pos):
			out.append(p)
	return out
