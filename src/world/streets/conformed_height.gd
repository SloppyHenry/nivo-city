class_name ConformedHeight
extends GroundHeight
## Terrain that adapts to the streets (cuts and embankments).
##
## Below every street and a shoulder next to it the ground is at
## roadway height. Beside it the terrain may deviate from the roadway by at most
## [const SLOPE] m per meter of distance: a slope above is cut back into a
## cut slope, a dip below is filled into an embankment,
## as in road construction. Several streets intersect their slope cones; the foot
## of the slope blends smoothly into the natural hillside.

## Width of the flat shoulder next to the roadway in m.
const SHOULDER := 3.0
## Slope gradient (height per meter); 1.0 = 1:1 like typical hillside cuts.
## Must be steeper than the hillside (up to ≈ 0.5), otherwise the slope never ends.
const SLOPE := 1.0
## Reach of the slope cone in m; beyond it, it widens steeply over FADE m,
## so it doesn't break off at the edge.
const REACH := 40.0
const FADE := 15.0
## Rounding at the foot and the top edge of the slope in m.
const ROUND := 3.0
## Cell size of the search grid in m.
const CELL := 64.0

## Natural terrain.
var base: GroundHeight
## Grid cell -> list of [a: Vector3, b: Vector3, half: float, cap_a: bool, cap_b: bool]
## (cap: the end is a tunnel mouth, nothing beyond it is cut).
var _cells: Dictionary = {}


## Terrain [base], adapted to all streets, paths and stairs from [plan]. Bridges and
## tunnels ([StreetKind]) leave the natural terrain; a cut ends at a tunnel mouth with a
## vertical face (the hill above the portal stays).
static func create(plan: StreetPlanData, ground: GroundHeight) -> ConformedHeight:
	var c := ConformedHeight.new()
	c.base = ground
	for r: StreetPlanData.Poly in plan.roads:
		var half := StreetGraph.road_half(r.cls) + StreetGraph.SIDEWALK_WIDTH[r.cls]
		for piece: Dictionary in StreetKind.pieces(r.points, r.kinds):
			if int(piece["kind"]) >= StreetKind.BRIDGE:
				continue
			var pts: Array[Vector3] = piece["points"]
			var n := pts.size() - 1
			for j: int in n:
				var cap_a := j == 0 and int(piece["a"]) == StreetKind.TUNNEL
				var cap_b := j == n - 1 and int(piece["b"]) == StreetKind.TUNNEL
				c._insert(pts[j], pts[j + 1], half, cap_a, cap_b)
	return c


## Height at (x, z): natural hillside, limited to the slope cones of all
## nearby streets. On the roadway (distance 0) exactly the roadway height.
func height_at(x: float, z: float) -> float:
	var nat := base.height_at(x, z)
	var p := Vector2(x, z)
	var lo := -INF
	var hi := INF
	var near := INF
	for seg: Array in _cells.get(Vector2i(floori(x / CELL), floori(z / CELL)), []):
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var a2 := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - a2
		var raw := (p - a2).dot(ab) / maxf(ab.length_squared(), 1e-9)
		if (bool(seg[3]) and raw < 0.0) or (bool(seg[4]) and raw > 1.0):
			continue
		var t := clampf(raw, 0.0, 1.0)
		var out := maxf(p.distance_to(a2 + ab * t) - float(seg[2]) - SHOULDER, 0.0)
		if out > REACH + FADE:
			continue
		var y := lerpf(a.y, b.y, t)
		var fade := 2.0 * pow(maxf(out - REACH, 0.0), 2.0)
		lo = maxf(lo, y - SLOPE * out - fade)
		hi = minf(hi, y + SLOPE * out + fade)
		near = minf(near, out)
	if near == INF:
		return nat
	if lo > hi:
		return (lo + hi) * 0.5
	var k := minf(ROUND, near * 0.5)
	return _smin(_smax(nat, lo, k), hi, k)


## Smooth maximum with rounding width [k] (k = 0: hard maximum).
static func _smax(a: float, b: float, k: float) -> float:
	if k <= 1e-6:
		return maxf(a, b)
	var h := clampf(0.5 + 0.5 * (a - b) / k, 0.0, 1.0)
	return lerpf(b, a, h) + k * h * (1.0 - h) * 0.5


static func _smin(a: float, b: float, k: float) -> float:
	return -_smax(-a, -b, k)


## Enter the segment into all cells its range of influence touches.
func _insert(a: Vector3, b: Vector3, half: float, cap_a := false, cap_b := false) -> void:
	var reach := half + SHOULDER + REACH + FADE
	var lo := Vector2(minf(a.x, b.x), minf(a.z, b.z)) - Vector2.ONE * reach
	var hi := Vector2(maxf(a.x, b.x), maxf(a.z, b.z)) + Vector2.ONE * reach
	for cx: int in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for cz: int in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not _cells.has(key):
				_cells[key] = []
			_cells[key].append([a, b, half, cap_a, cap_b])
