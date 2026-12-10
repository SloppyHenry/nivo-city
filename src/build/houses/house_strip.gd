class_name HouseStrip
extends RefCounted
## "Fill district" along a street: where no block is enclosed by streets, a lot
## strip on the pointer's side of the nearest street stands in for the block.
## Pure geometry, testable.

## Length of one strip along the street (m).
const LENGTH := 60.0
## Depth of the strip behind the sidewalk (m).
const DEPTH := 28.0
## The pointer must be at most this far from the sidewalk edge (m).
const REACH := 40.0


## Strip block at [p] next to the nearest of [bands]; null if no street is close.
static func at(p: Vector2, bands: Array[BuildingSnap.Band]) -> BlockFinder.Block:
	var hit := BuildingSnap.nearest(p, bands)
	var i := int(hit["index"])
	if i < 0:
		return null
	var band: BuildingSnap.Band = bands[i]
	var edge := float(hit["dist"]) - band.half
	if edge > REACH or band.a.is_equal_approx(band.b):
		return null
	var dir := (band.b - band.a).normalized()
	var foot: Vector2 = hit["foot"]
	var normal := Vector2(-dir.y, dir.x)
	if (p - foot).dot(normal) < 0.0:
		normal = -normal
	var near := band.half + 0.5
	var far := near + DEPTH
	var h := LENGTH * 0.5
	var pts := PackedVector2Array(
		[
			foot - dir * h + normal * near,
			foot + dir * h + normal * near,
			foot + dir * h + normal * far,
			foot - dir * h + normal * far,
		]
	)
	if Geometry2D.is_polygon_clockwise(pts):
		pts.reverse()
	var b := BlockFinder.Block.new()
	b.polygon = pts
	b.area = LENGTH * DEPTH
	return b


## Center of strip [b] (to keep strips of one stroke from overlapping).
static func center(b: BlockFinder.Block) -> Vector2:
	var c := Vector2.ZERO
	for v: Vector2 in b.polygon:
		c += v
	return c / float(maxi(1, b.polygon.size()))
