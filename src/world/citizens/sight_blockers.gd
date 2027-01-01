class_name SightBlockers
extends RefCounted
## Building footprints as walls for the eye: is a spot on the sidewalk hidden from the
## camera behind a building? Buildings carry no collision, so the test runs in xz on the
## footprints (they are all taller than a person). [CitizenRecycler] lets people appear
## and vanish only where nobody sees it.

## Footprints smaller than this (m²) hide nothing (benches, kiosks, play pieces).
const MIN_AREA := 30.0
## Cell size of the lookup grid (m) and sample step along a line of sight.
const CELL := 12.0

var _polys: Array[PackedVector2Array] = []
## Cell -> indices into [member _polys].
var _grid: Dictionary = {}


## Blockers from the footprints of [param buildings].
static func build(buildings: Array[GlbPlacement]) -> SightBlockers:
	var out := SightBlockers.new()
	for b: GlbPlacement in buildings:
		out.add_building(b)
	return out


## Adds the footprint of [param b] if it hides anything.
func add_building(b: GlbPlacement) -> void:
	if b.footprint.size() < 3 or YardModels.has(YardModels.key_of(b)):
		return
	for part: PackedVector2Array in b.outlines():
		if absf(_area(part)) >= MIN_AREA:
			add(part)


## Adds one footprint (world xz).
func add(poly: PackedVector2Array) -> void:
	var k := _polys.size()
	_polys.append(poly)
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p: Vector2 in poly:
		lo = lo.min(p)
		hi = hi.max(p)
	for x: int in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for z: int in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			var c := Vector2i(x, z)
			if not _grid.has(c):
				_grid[c] = PackedInt32Array()
			_grid[c] = (_grid[c] as PackedInt32Array) + PackedInt32Array([k])


## Number of footprints.
func count() -> int:
	return _polys.size()


## Does a building stand between [param from] and [param to] (xz)? A footprint the
## camera itself stands in (an interior) does not count.
func blocked(from: Vector2, to: Vector2) -> bool:
	var seen := {}
	var steps := maxi(1, ceili(from.distance_to(to) / (CELL * 0.5)))
	for s: int in steps + 1:
		var p := from.lerp(to, float(s) / steps)
		var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
		for k: int in _grid.get(c, PackedInt32Array()):
			if seen.has(k):
				continue
			seen[k] = true
			if _crosses(_polys[k], from, to):
				return true
	return false


func _crosses(poly: PackedVector2Array, from: Vector2, to: Vector2) -> bool:
	if Geometry2D.is_point_in_polygon(from, poly):
		return false
	var n := poly.size()
	for i: int in n:
		if Geometry2D.segment_intersects_segment(from, to, poly[i], poly[(i + 1) % n]) != null:
			return true
	return false


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i: int in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5
