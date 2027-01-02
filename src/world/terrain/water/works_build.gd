class_name WorksBuild
extends RefCounted
## Builds water structures from editor input and carves them into the terrain, through the
## native kernels (`WaterWorksNative`, Rust). Without the library nothing is built.

## Free board of a dam crest over its lake, in m (same as Rust `dam::FREEBOARD`).
const FREEBOARD := 1.5
## Probe distance for water next to a wall or basin edge, in m.
const PROBE := 8.0
## How far an open side of a basin reaches out over a dry shore to the water, in m.
const SHORE_REACH := 12


static func available() -> bool:
	return ClassDB.class_exists(&"WaterWorksNative")


## Shore wall or quay ([param kind] "mauer"/"kai") along [param pts]: crest [param above] m over
## the water next to it; land side is the higher side.
static func wall(f: HeightField, kind: String, pts: PackedVector2Array, above: float) -> Dictionary:
	if not available() or pts.size() < 2:
		return {}
	var side: float = ClassDB.class_call_static(
		&"WaterWorksNative",
		&"land_side",
		f.heights,
		Vector2i(f.cols, f.rows),
		f.origin,
		f.cell,
		pts
	)
	var level := _water_near(f, pts, -side)
	return {
		"art": kind,
		"punkte": pts.duplicate(),
		"offen": PackedByteArray(),
		"krone": level + above,
		"pegel": level,
		"tiefe": 2.5,
		"seite": side,
		"strasse": false,
	}


## Harbour basin over polygon [param pts]; edges next to water stay open. Empty if no edge
## touches water.
static func basin(
	f: HeightField, pts: PackedVector2Array, above: float, depth: float
) -> Dictionary:
	if not available() or pts.size() < 3:
		return {}
	var open := PackedByteArray()
	var level := INF
	for i: int in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var mid := (a + b) * 0.5
		var out := (b - a).normalized().rotated(PI * 0.5) * PROBE
		var lv := f.water_height_at(mid.x, mid.y)
		for q: Vector2 in [mid + out, mid - out]:
			if is_nan(lv):
				lv = f.water_height_at(q.x, q.y)
		open.append(0 if is_nan(lv) else 1)
		if not is_nan(lv):
			level = minf(level, lv)
	if level == INF:
		return {}
	return {
		"art": "becken",
		"punkte": _over_shore(f, pts, open),
		"offen": open,
		"krone": level + above,
		"pegel": level,
		"tiefe": depth,
		"seite": 1.0,
		"strasse": false,
	}


## [param pts] with the open sides moved out over the shore of the neighbouring water:
## the dry strip of that shore would stay as a bar of land between the two.
static func _over_shore(
	f: HeightField, pts: PackedVector2Array, open: PackedByteArray
) -> PackedVector2Array:
	var out := pts.duplicate()
	for i: int in pts.size():
		if open[i] == 0:
			continue
		var j := (i + 1) % pts.size()
		var mid := (pts[i] + pts[j]) * 0.5
		var n := (pts[j] - pts[i]).normalized().rotated(PI * 0.5)
		if Geometry2D.is_point_in_polygon(mid + n, pts):
			n = -n
		var dry := 0
		for d: int in range(1, SHORE_REACH):
			var q := mid + n * d
			if is_nan(f.water_height_at(q.x, q.y)):
				dry = d
		if dry > 0:
			out[i] += n * (dry + 1)
			out[j] += n * (dry + 1)
	return out


## Dam from [param a] to [param b] holding water [param rise] m above the lowest ground of the
## line; [param road] puts a road on the crest.
static func dam(f: HeightField, a: Vector2, b: Vector2, rise: float, road: bool) -> Dictionary:
	if not available():
		return {}
	var low := INF
	for i: int in 33:
		var p := a.lerp(b, i / 32.0)
		low = minf(low, f.height_at(p.x, p.y))
	var d := {
		"art": "staumauer",
		"punkte": PackedVector2Array([a, b]),
		"offen": PackedByteArray([0, 0]),
		"krone": low + rise + FREEBOARD,
		"pegel": low + rise,
		"tiefe": 0.0,
		"seite": 1.0,
		"strasse": road,
	}
	fill_dam(f, d)
	return d


## Fills the lake of dam [param d] (cells, level, seed) from the heights of [param f].
static func fill_dam(f: HeightField, d: Dictionary) -> void:
	d["zellen"] = PackedInt32Array()
	if not available():
		return
	var pts: PackedVector2Array = d["punkte"]
	var r: Dictionary = ClassDB.class_call_static(
		&"WaterWorksNative",
		&"dam_fill",
		f.heights,
		Vector2i(f.cols, f.rows),
		f.origin,
		f.cell,
		pts[0],
		pts[1],
		float(d["krone"]),
		float(d["pegel"]),
		WaterBed.MAX_LAKE
	)
	d["zellen"] = r["zellen"]
	d["pegel"] = float(r["pegel"])
	d["see"] = r["punkt"]


## Terrain grid [param hs] (as in [method WaterBed.carve]) shaped by all structures of [param f].
static func carve(
	f: HeightField, hs: PackedFloat32Array, w: int, start: Vector2, step: float
) -> PackedFloat32Array:
	var works := f.waters.works
	if works.is_empty() or not available():
		return hs
	if not works.touches(Rect2(start, Vector2.ONE * step * (w - 1))):
		return hs
	var packed := works.packed()
	return ClassDB.class_call_static(&"WaterWorksNative", &"carve_grid", packed, hs, w, start, step)


## Falls and rapids of river [param r]: [from, to, drop, fall (1/0)] per place.
static func falls(r: PackedFloat32Array, step: float) -> PackedFloat32Array:
	if not available():
		return PackedFloat32Array()
	return ClassDB.class_call_static(&"WaterWorksNative", &"falls", r, step)


## River [param r] with a fall of [param height] m at point [param at].
static func set_fall(r: PackedFloat32Array, at: int, height: float) -> PackedFloat32Array:
	if not available():
		return r
	return ClassDB.class_call_static(&"WaterWorksNative", &"set_fall", r, at, height)


## Water level on side [param side] of the line (the lowest found), else the sea level.
static func _water_near(f: HeightField, pts: PackedVector2Array, side: float) -> float:
	var level := INF
	for i: int in pts.size() - 1:
		var mid := (pts[i] + pts[i + 1]) * 0.5
		var d := (pts[i + 1] - pts[i]).normalized()
		var n := Vector2(-d.y, d.x) * side
		for k: float in [0.0, 4.0, PROBE, PROBE * 2.0]:
			var lv := f.water_height_at(mid.x + n.x * k, mid.y + n.y * k)
			if not is_nan(lv):
				level = minf(level, lv)
	return level if level != INF else HeightField.SEA_LEVEL
