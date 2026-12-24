class_name HarbourBasins
extends RefCounted
## Harbour basins of a map in the flat city water (map key `gelaende.hafenbecken`): outlines
## with an even depth and upright edges (quays) at the level of the city water. They dredge the
## city river where they overlap it. [WaterQuery] hands them to the lookup, [HarbourView] draws
## water, quay walls and ground.

const KEY := "hafenbecken"
const MAX_BASINS := 64
const MAX_POINTS := 500
const MAX_DEPTH := 20.0
## The terrain mesh dives below the basin this far (m) before the quay, so that no slanted
## triangle of it reaches into the water; [constant HarbourMesh.APRON] covers the gap.
const NEAR := 2.9

## One {"punkte": PackedVector2Array, "tiefe": float, "nah": PackedVector2Array, "box": Rect2}
## per basin; "nah" is the outline [constant NEAR] wider, "box" its bounds.
var list: Array[Dictionary] = []


func is_empty() -> bool:
	return list.is_empty()


func add(points: PackedVector2Array, depth: float) -> void:
	var wide := points
	for ring: PackedVector2Array in Geometry2D.offset_polygon(points, NEAR):
		if not Geometry2D.is_polygon_clockwise(ring):
			wide = ring
	var box := Rect2(wide[0], Vector2.ZERO)
	for p: Vector2 in wide:
		box = box.expand(p)
	list.append({"punkte": points, "tiefe": depth, "nah": wide, "box": box})


func touches(r: Rect2) -> bool:
	for h: Dictionary in list:
		if (h["box"] as Rect2).intersects(r):
			return true
	return false


## true if [param p] (xz) lies in a basin.
func holds(p: Vector2) -> bool:
	for h: Dictionary in list:
		if (h["box"] as Rect2).has_point(p):
			if Geometry2D.is_point_in_polygon(p, h["punkte"]):
				return true
	return false


## Depth of the deepest basin within [constant NEAR] of [param p]; NAN without one.
func depth_near(p: Vector2) -> float:
	var best := NAN
	for h: Dictionary in list:
		var deeper: bool = not float(h["tiefe"]) <= best
		if deeper and (h["box"] as Rect2).has_point(p):
			if Geometry2D.is_point_in_polygon(p, h["nah"]):
				best = float(h["tiefe"])
	return best


func outlines() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for h: Dictionary in list:
		out.append(h["punkte"])
	return out


func depths() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for h: Dictionary in list:
		out.append(float(h["tiefe"]))
	return out


## `[{"punkte": [[x, z], …], "tiefe": m}, …]` for the map.
func encode() -> Array:
	var out: Array = []
	for h: Dictionary in list:
		var pts: Array = []
		for p: Vector2 in h["punkte"] as PackedVector2Array:
			pts.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
		out.append({"punkte": pts, "tiefe": snappedf(float(h["tiefe"]), 0.001)})
	return out


## Basins from [param v]; none for null, null for broken data.
static func decode(v: Variant) -> HarbourBasins:
	var out := HarbourBasins.new()
	if v == null:
		return out
	if not v is Array or (v as Array).size() > MAX_BASINS:
		return null
	for e: Variant in v as Array:
		if not e is Dictionary:
			return null
		var pts := _points((e as Dictionary).get("punkte"))
		var depth: Variant = (e as Dictionary).get("tiefe")
		if pts.is_empty() or not _num(depth) or float(depth) <= 0.0 or float(depth) > MAX_DEPTH:
			return null
		out.add(pts, float(depth))
	return out


static func _points(v: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not v is Array or (v as Array).size() < 3 or (v as Array).size() > MAX_POINTS:
		return out
	for p: Variant in v as Array:
		if not p is Array or (p as Array).size() != 2 or not _num(p[0]) or not _num(p[1]):
			return PackedVector2Array()
		out.append(Vector2(float(p[0]), float(p[1])))
	if Geometry2D.triangulate_polygon(out).is_empty():
		return PackedVector2Array()
	if Geometry2D.is_polygon_clockwise(out):
		out.reverse()
	return out


static func _num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and absf(float(v)) <= MapData.LIMIT
