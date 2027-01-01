class_name GlbPlacement
extends RefCounted
## A placed GLB building (data only): group/model under
## `res://assets/models/` and world transform. Mirroring is in the transform
## (determinant < 0). Built by [IslandPlanner] and [BlockBuildingPlanner].

## Folder under `assets/models/` (e.g. `broadway`, `hochhaeuser`).
var group: String = ""
## File name without `.glb`.
var model: String = ""
## World transform of the GLB origin.
var transform: Transform3D = Transform3D.IDENTITY
## Footprint in world xz (for tests and the overlap check).
var footprint: PackedVector2Array = PackedVector2Array()
## Area from the street plan.
var area_name: String = ""
## Optional top attachment (`insel_spitze_*`) and its position relative to the building.
var addon: String = ""
var addon_offset: Vector3 = Vector3.ZERO
## Setback from the block edge (m); the space in front is room for a front yard.
var setback: float = 0.0
## Pavement between sidewalk and facade when the building had to move back
## from the street (world xz, empty = none).
var pave: PackedVector2Array = PackedVector2Array()
## Stands on a street with stored heights: [member transform] has the final height already, the
## terrain adds nothing ([StoredHeights]).
var on_profile: bool = false
## Changes of the map to the shop in this house ([HouseKind]); empty = its standard.
var shop: Dictionary = {}


## What of it stands on the ground (world xz): [member footprint], or for a large model its
## true parts with courts and passages between them ([BuildingOutline]). Empty without a footprint.
func outlines() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if footprint.size() < 3:
		return out
	for part: PackedVector2Array in BuildingOutline.of(group + "/" + model):
		var world := PackedVector2Array()
		for v: Vector2 in part:
			var at := transform * Vector3(v.x, 0.0, v.y)
			world.append(Vector2(at.x, at.z))
		out.append(world)
	if out.is_empty():
		out.append(footprint)
	return out


## Path to the GLB.
func path() -> String:
	return "res://assets/models/%s/%s.glb" % [group, model]


## Transform from origin [origin] (xz), model +X direction [right] and
## model −Z direction [forward] (both world xz, unit vectors), height [y].
static func frame(origin: Vector2, right: Vector2, forward: Vector2, y: float) -> Transform3D:
	var basis := Basis(
		Vector3(right.x, 0.0, right.y), Vector3.UP, Vector3(-forward.x, 0.0, -forward.y)
	)
	return Transform3D(basis, Vector3(origin.x, y, origin.y))


## Blender xy point of the model in world xz under [xf].
static func to_world(xf: Transform3D, blender_xy: Vector2) -> Vector2:
	var p := xf * Vector3(blender_xy.x, 0.0, -blender_xy.y)
	return Vector2(p.x, p.z)


## Ganzer Grundriss (Blender-xy) in Welt-xz.
static func polygon_to_world(xf: Transform3D, poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v: Vector2 in poly:
		out.append(to_world(xf, v))
	return out


## Area of [poly] that lies outside [outer] (m²).
static func outside_area(poly: PackedVector2Array, outer: PackedVector2Array) -> float:
	var inside := 0.0
	for part: PackedVector2Array in Geometry2D.intersect_polygons(poly, outer):
		inside += absf(_area(part))
	return maxf(absf(_area(poly)) - inside, 0.0)


## true if [poly] intersects one of the polygons in [others].
static func overlaps(poly: PackedVector2Array, others: Array[PackedVector2Array]) -> bool:
	var box := bounds(poly)
	for o: PackedVector2Array in others:
		if not box.intersects(bounds(o)):
			continue  # Pre-test: separate bounding rectangles never intersect
		if overlaps_one(poly, o):
			return true
	return false


## true if [a] and [b] intersect by more than 0.25 m².
static func overlaps_one(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for part: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
		if absf(_area(part)) > 0.25:
			return true
	return false


static func bounds(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for v: Vector2 in poly:
		r = r.expand(v)
	return r


static func _area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i: int in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5
