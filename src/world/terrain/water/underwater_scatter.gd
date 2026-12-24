class_name UnderwaterScatter
extends RefCounted
## Where stones, water plants and city finds lie on the ground under water: fixed from the
## position alone (a hash of the cell), so every player sees the same, and only cells near the
## camera are asked. Height and depth come from [WaterQuery].

enum Kind { NONE, STONE, PLANT, FIND, LOW_PLANT }

## Cell edge (m); one thing at most per cell.
const CELL := 2.5
## Water shallower than this stays bare (wading zone).
const MIN_DEPTH := 0.6
## Share of cells with a stone, a plant (full and simple stage) and a find.
const STONE_SHARE := 0.18
const PLANT_SHARE := 0.22
const PLANT_SHARE_SIMPLE := 0.1
const FIND_SHARE := 0.02
## Share of the plants that are low and broad-leaved instead of tall blades.
const LOW_SHARE := 0.4


## Stable number 0 … 1 for a cell and a salt.
static func hash01(cell: Vector2i, salt: int) -> float:
	var h := (cell.x * 73856093) ^ (cell.y * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / float(0x1000000)


## What lies in [param cell], independent of the water (NONE for most cells).
static func kind_of(cell: Vector2i, full: bool) -> Kind:
	var r := hash01(cell, 1)
	var plants := PLANT_SHARE if full else PLANT_SHARE_SIMPLE
	if r < FIND_SHARE:
		return Kind.FIND
	if r < FIND_SHARE + STONE_SHARE:
		return Kind.STONE
	if r < FIND_SHARE + STONE_SHARE + plants:
		return Kind.LOW_PLANT if hash01(cell, 6) < LOW_SHARE else Kind.PLANT
	return Kind.NONE


## Spot in the cell on the ground (x, z), turn (rad) and size factor.
static func spot(cell: Vector2i) -> Vector4:
	var x := (float(cell.x) + 0.15 + 0.7 * hash01(cell, 2)) * CELL
	var z := (float(cell.y) + 0.15 + 0.7 * hash01(cell, 3)) * CELL
	return Vector4(x, z, hash01(cell, 4) * TAU, 0.6 + 0.8 * hash01(cell, 5))


## Cells within [param radius] m of [param center] (x, z).
static func cells_near(center: Vector2, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lo := Vector2i(floori((center.x - radius) / CELL), floori((center.y - radius) / CELL))
	var hi := Vector2i(floori((center.x + radius) / CELL), floori((center.y + radius) / CELL))
	for cz: int in range(lo.y, hi.y + 1):
		for cx: int in range(lo.x, hi.x + 1):
			var mid := (Vector2(cx, cz) + Vector2(0.5, 0.5)) * CELL
			if mid.distance_to(center) <= radius:
				out.append(Vector2i(cx, cz))
	return out


## Things near [param center]: per kind a list of transforms on the wet ground.
static func place(center: Vector2, radius: float, full: bool) -> Dictionary:
	var out := {Kind.STONE: [], Kind.PLANT: [], Kind.FIND: [], Kind.LOW_PLANT: []}
	var cells := cells_near(center, radius)
	var spots := PackedVector2Array()
	var kinds: Array[int] = []
	var extra: Array[Vector4] = []
	for c: Vector2i in cells:
		var k := kind_of(c, full)
		if k == Kind.NONE:
			continue
		var s := spot(c)
		spots.append(Vector2(s.x, s.y))
		kinds.append(k)
		extra.append(s)
	var water := WaterQuery.at_many(spots)
	for i: int in kinds.size():
		var w := WaterSample.from_packed(water, i * WaterQuery.STRIDE)
		if not w.wet() or w.depth < MIN_DEPTH:
			continue
		var s := extra[i]
		var b := Basis(Vector3.UP, s.z).scaled(Vector3.ONE * s.w)
		(out[kinds[i]] as Array).append(Transform3D(b, Vector3(s.x, w.bed, s.y)))
	return out
