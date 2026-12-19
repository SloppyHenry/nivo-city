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
## Tunnel mouths ([method TunnelPortal.of_line]), set on the main thread with the terrain.
var portals: Array = []
## Pier places of all bridges ([method place_piers]): [deck point, direction (xz), id,
## street class].
var piers: Array = []
var _pier_grid := {}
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


## Pier places along every bridge stretch of the whole lines, outside water and streets
## ([code]StreetKindNative.piers[/code]). Main thread, after [member field] is set.
func place_piers() -> void:
	piers.clear()
	_pier_grid.clear()
	if not ClassDB.class_exists(StreetKind.NATIVE):
		return
	for r: StreetPlanData.Poly in polys:
		for run: Array in StreetKind.runs(r.kinds, StreetKind.BRIDGE):
			var a := float(run[0])
			var len := float(run[1]) - a
			var flags := PackedByteArray()
			var s := 0.0
			while s <= len + 1e-3:
				flags.append(1 if blocked(StreetKindCut.at(r.points, a + s)[0]) else 0)
				s += BridgeMesher.STEP
			var at: PackedFloat32Array = ClassDB.class_call_static(
				StreetKind.NATIVE, &"piers", len, BridgeMesher.STEP, flags
			)
			for x: float in at:
				var hit := StreetKindCut.at(r.points, a + x)
				var q: Vector3 = hit[0]
				piers.append([q, hit[1], piers.size(), r.cls])
				_add_pier(_key(q.x, q.z), piers.size() - 1)


## Pier place within [param reach] m (xz, same level) of [param p]; empty if none.
func pier_near(p: Vector3, reach: float) -> Array:
	var best := reach
	var out: Array = []
	for i: int in _pier_grid.get(_key(p.x, p.z), []):
		var q: Vector3 = piers[i][0]
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d <= best and absf(q.y - p.y) < LEVEL:
			best = d
			out = piers[i]
	return out


func _add_pier(c: Vector2i, i: int) -> void:
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			var k := c + Vector2i(dx, dz)
			if not _pier_grid.has(k):
				_pier_grid[k] = []
			_pier_grid[k].append(i)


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
