class_name StreetKindIndex
extends RefCounted
## Search index over the classified streets of a plan ([StreetKind]): which construction
## kind a point of a street graph edge has, and whether another street runs below a
## bridge (no pier there). Built once per plan ([method of]).

## Edge length of the search cells in m.
const CELL := 32.0
## Largest xz distance of a point to its plan line in m and largest height difference.
const NEAR := 2.0
const LEVEL := 2.0

## true if at least one line carries stretches (otherwise the old height rule applies).
var active := false
## Terrain with water (piers avoid it); may be null.
var field: HeightField
## All classified streets of the plan (tunnels are built from them, also in partial plans).
var polys: Array[StreetPlanData.Poly] = []
## Cell -> list of [a: Vector3, b: Vector3, s_a: float, poly: Poly].
var _grid := {}


## Index of [param plan] (cached on the plan).
static func of(plan: StreetPlanData) -> StreetKindIndex:
	if plan.kind_index == null:
		var k := StreetKindIndex.new()
		k._build(plan)
		plan.kind_index = k
	return plan.kind_index


## Kind at [param p] (a point on a street); -1 without a classified line nearby.
func kind_at(p: Vector3) -> int:
	var hit := _nearest(p, LEVEL)
	if hit.is_empty():
		return -1
	var poly: StreetPlanData.Poly = hit[1]
	return StreetKind.at(poly.kinds, float(hit[0]))


## true if at [param p] a pier may not stand: water, or a street clearly below the deck.
func blocked(p: Vector3) -> bool:
	if field != null and field.is_water_at(p.x, p.z):
		return true
	for seg: Array in _grid.get(_key(p.x, p.z), []):
		var poly: StreetPlanData.Poly = seg[3]
		var half := StreetGraph.band_half(maxi(poly.cls, 0)) + 1.5
		var f := _foot(p, seg)
		if float(f[0]) < half and float(f[1]) < p.y - LEVEL:
			return true
	return false


func _build(plan: StreetPlanData) -> void:
	for r: StreetPlanData.Poly in plan.roads:
		if r.kinds.is_empty():
			continue
		active = true
		polys.append(r)
		var acc := 0.0
		for i: int in r.points.size() - 1:
			var a := r.points[i]
			var b := r.points[i + 1]
			var lo := Vector2i(floori(minf(a.x, b.x) / CELL), floori(minf(a.z, b.z) / CELL))
			var hi := Vector2i(floori(maxf(a.x, b.x) / CELL), floori(maxf(a.z, b.z) / CELL))
			for cx: int in range(lo.x - 1, hi.x + 2):
				for cz: int in range(lo.y - 1, hi.y + 2):
					var key := Vector2i(cx, cz)
					if not _grid.has(key):
						_grid[key] = []
					_grid[key].append([a, b, acc, r])
			acc += Vector2(b.x - a.x, b.z - a.z).length()


## [station, poly] of the nearest line within [constant NEAR] and [param level] of y.
func _nearest(p: Vector3, level: float) -> Array:
	var best := NEAR
	var out: Array = []
	for seg: Array in _grid.get(_key(p.x, p.z), []):
		var f := _foot(p, seg)
		if float(f[0]) < best and absf(float(f[1]) - p.y) <= level:
			best = float(f[0])
			out = [float(seg[2]) + float(f[2]), seg[3]]
	return out


## [xz distance, height, distance from the piece start] of [param p] to piece [param seg].
static func _foot(p: Vector3, seg: Array) -> Array:
	var a: Vector3 = seg[0]
	var b: Vector3 = seg[1]
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
	return [(ap - ab * t).length(), lerpf(a.y, b.y, t), ab.length() * t]


static func _key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))
