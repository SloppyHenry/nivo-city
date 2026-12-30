class_name WaterBed
extends RefCounted
## GDScript side of the native water kernels (`WaterNative`, Rust): river profile, bed
## cross-section and lake fill. Without the library rivers are not carved and lakes stay
## empty; the map still loads.

## Spacing of the river points in m.
const STEP := 6.0
## Largest lake in cells (8 m: 2.5 km²).
const MAX_LAKE := 40000
## Fine mesh subdivision of tiles with a river (2 m instead of 4 m): smooth banks.
const RIVER_SUB := 4


static func available() -> bool:
	return ClassDB.class_exists(&"WaterNative")


## River through the clicked points [param clicked] (xz), source first; empty without
## the library or for fewer than two points.
static func river(
	f: HeightField, clicked: PackedVector2Array, width: float, depth: float
) -> PackedFloat32Array:
	if not available() or clicked.size() < 2:
		return PackedFloat32Array()
	return ClassDB.class_call_static(
		&"WaterNative",
		&"river_build",
		f.heights,
		Vector2i(f.cols, f.rows),
		f.origin,
		f.cell,
		clicked,
		width,
		depth,
		STEP
	)


## Levels made monotone (never rising, not below the sea).
static func monotone(levels: PackedFloat32Array) -> PackedFloat32Array:
	if not available():
		return levels
	return ClassDB.class_call_static(&"WaterNative", &"monotone", levels)


## Nearest place of river [param r] to [param p]: [distance, half width, depth, level].
static func near(r: PackedFloat32Array, p: Vector2) -> PackedFloat32Array:
	if not available():
		return PackedFloat32Array()
	return ClassDB.class_call_static(&"WaterNative", &"river_near", r, p)


## Lake at [param seed] up to [param level]: {"zellen", "pegel"} (level lowered below the
## rim if the water would run over).
static func lake(f: HeightField, seed: Vector2, level: float) -> Dictionary:
	if not available():
		return {"zellen": PackedInt32Array(), "pegel": level}
	return ClassDB.class_call_static(
		&"WaterNative",
		&"lake_fill",
		f.heights,
		Vector2i(f.cols, f.rows),
		f.origin,
		f.cell,
		seed,
		level,
		MAX_LAKE
	)


## Height grid [param hs] ([param w]², point (j, k) at [param start] + (j, k) · [param step])
## with all river beds of [param f] carved in, then the water structures on top (a wall's
## dredged front must not be lifted again by a river bank).
static func carve(
	f: HeightField, hs: PackedFloat32Array, w: int, start: Vector2, step: float
) -> PackedFloat32Array:
	if not f.waters.rivers.is_empty() and available():
		var area := Rect2(start, Vector2.ONE * step * (w - 1))
		if f.waters.touches(area):
			var rs: Array[PackedFloat32Array] = f.waters.rivers
			hs = ClassDB.class_call_static(&"WaterNative", &"carve_grid", rs, hs, w, start, step)
	return WorksBuild.carve(f, hs, w, start, step)


## Fine subdivision for tile [param t]: finer where a river runs.
static func fine_sub(f: HeightField, t: Vector2i, base: int) -> int:
	var r := f.tile_rect(t)
	if f.waters.works.touches(r) or f.waters.harbours.touches(r):
		return maxi(base, RIVER_SUB)
	if f.waters.rivers.is_empty():
		return base
	for i: int in f.waters.rivers.size():
		if f.waters.river_box(i).intersects(r):
			return maxi(base, RIVER_SUB)
	return base
