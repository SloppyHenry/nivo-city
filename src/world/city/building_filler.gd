class_name BuildingFiller
extends RefCounted
## Viertel-Füller des Gebäude-Editors: füllt ein Polygon mit Gebäuden. Straßenränder zuerst
## (an wichtigen Straßen höhere Modelle), dann Ecken mit Eckgebäuden, dann das Blockinnere.
## Modelle werden gewichtet zufällig gezogen (Seed), das gleiche Modell nie zweimal nebeneinander.
## Straßen und [param taken] bleiben frei. Rein, testbar.

## Rasterabstand der Suche im Blockinneren (m).
const INNER_STEP := 10.0
## Im Blockinneren bleibt so viel Abstand zur Bandkante (m), sonst bleibt es dem Straßenrand.
const INNER_MARGIN := 2.0
## Anteil der Rasterpunkte im Blockinneren, die übersprungen werden (Lücken für Höfe).
const INNER_SKIP := 0.2
## Stärke des Höhen-Einflusses je nach Straßenklasse.
const HEIGHT_BIAS := 1.6


## Läuft über [param opts]: "seed" (int), "info" (key -> {"h": Höhe, "corner": bool, "w": Gewicht}).
## Rückgabe: Einträge {key, x, z, rot}. [param taken] wird um neue Grundrisse ergänzt.
static func fill(
	area: PackedVector2Array,
	keys: Array[String],
	rects: Dictionary,
	bands: Array[BuildingSnap.Band],
	taken: Array[PackedVector2Array],
	opts: Dictionary = {}
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if keys.is_empty() or area.size() < 3:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = int(opts.get("seed", 0))
	var info: Dictionary = opts.get("info", {})
	var ctx := {
		"area": area,
		"rects": rects,
		"bands": bands,
		"taken": taken,
		"out": out,
		"rng": rng,
		"ranks": _height_ranks(keys, info),
		"info": info,
		"normal": _normal_keys(keys, info),
		"corner": _corner_keys(keys, info),
		"half": _half_range(bands),
	}
	_fill_corners(ctx)
	var box := _box(area)
	for band: BuildingSnap.Band in bands:
		if _touches(band, box):
			var nrm := (band.b - band.a).normalized().orthogonal()
			var mid := (band.a + band.b) * 0.5
			for side: Vector2 in [mid + nrm, mid - nrm]:
				_fill_side(ctx, band, side)
	_fill_inner(ctx, box)
	return out


static func _box(area: PackedVector2Array) -> Rect2:
	var box := Rect2(area[0], Vector2.ZERO)
	for v: Vector2 in area:
		box = box.expand(v)
	return box


static func _touches(band: BuildingSnap.Band, area: Rect2) -> bool:
	var grown := area.grow(band.half + BuildingSnap.SNAP_DIST)
	return grown.has_point(band.a) or grown.has_point(band.b)


## key -> Rang 0..1 nach Höhe (0 = niedrigstes Modell). Ohne Höhen alle 0.5.
static func _height_ranks(keys: Array[String], info: Dictionary) -> Dictionary:
	var sorted: Array[String] = keys.duplicate()
	sorted.sort_custom(
		func(a: String, b: String) -> bool: return _height(info, a) < _height(info, b)
	)
	var ranks := {}
	for i: int in sorted.size():
		ranks[sorted[i]] = 0.5 if sorted.size() < 2 else float(i) / float(sorted.size() - 1)
	return ranks


static func _height(info: Dictionary, key: String) -> float:
	return float((info.get(key, {}) as Dictionary).get("h", 0.0))


static func _is_corner(info: Dictionary, key: String) -> bool:
	return bool((info.get(key, {}) as Dictionary).get("corner", false))


## Gewöhnliche Modelle (ohne Eckgebäude); gibt es nur Eckgebäude, gelten alle.
static func _normal_keys(keys: Array[String], info: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k: String in keys:
		if not _is_corner(info, k):
			out.append(k)
	return keys.duplicate() if out.is_empty() else out


static func _corner_keys(keys: Array[String], info: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k: String in keys:
		if _is_corner(info, k):
			out.append(k)
	return out


static func _half_range(bands: Array[BuildingSnap.Band]) -> Vector2:
	var lo := INF
	var hi := -INF
	for b: BuildingSnap.Band in bands:
		lo = minf(lo, b.half)
		hi = maxf(hi, b.half)
	return Vector2(lo, hi)


## Wichtigkeit der Straße 0..1 (breite Straße = wichtig); eine Klasse allein: 0.5.
static func importance(ctx: Dictionary, half: float) -> float:
	var r: Vector2 = ctx["half"]
	return 0.5 if r.y - r.x < 0.01 else clampf((half - r.x) / (r.y - r.x), 0.0, 1.0)


## Gewichtet zufälliges Modell; wichtige Straße (imp→1) bevorzugt hohe, unwichtige niedrige.
static func pick(ctx: Dictionary, pool: Array[String], imp: float, avoid: String) -> String:
	var weights: Array[float] = []
	var total := 0.0
	for k: String in pool:
		var rank := float((ctx["ranks"] as Dictionary).get(k, 0.5))
		var w := float(((ctx["info"] as Dictionary).get(k, {}) as Dictionary).get("w", 1.0))
		w *= clampf(1.0 + (imp * 2.0 - 1.0) * (rank * 2.0 - 1.0) * HEIGHT_BIAS, 0.15, 3.0)
		if k == avoid and pool.size() > 1:
			w = 0.0
		weights.append(w)
		total += w
	var r: float = (ctx["rng"] as RandomNumberGenerator).randf() * total
	for i: int in pool.size():
		r -= weights[i]
		if r <= 0.0 and weights[i] > 0.0:
			return pool[i]
	return pool[pool.size() - 1]


static func _place(ctx: Dictionary, key: String, pos: Vector2, rot: float) -> bool:
	var rect: Rect2 = (ctx["rects"] as Dictionary)[key]
	var poly := BuildingSnap.footprint(pos, rot, rect)
	var bands: Array[BuildingSnap.Band] = ctx["bands"]
	var taken: Array[PackedVector2Array] = ctx["taken"]
	if (
		not Geometry2D.is_point_in_polygon(pos, ctx["area"])
		or not BuildingSnap.is_free(poly, bands, taken)
	):
		return false
	taken.append(poly)
	(ctx["out"] as Array[Dictionary]).append({"key": key, "x": pos.x, "z": pos.y, "rot": rot})
	return true


static func _fill_side(ctx: Dictionary, band: BuildingSnap.Band, side: Vector2) -> void:
	var length := band.a.distance_to(band.b)
	var imp := importance(ctx, band.half)
	var pool: Array[String] = ctx["normal"]
	var key := pick(ctx, pool, imp, "")
	var t := 0.0
	while t < length:
		var rect: Rect2 = (ctx["rects"] as Dictionary)[key]
		var at := BuildingSnap.front_at(band, t + rect.size.x * 0.5, side, rect)
		if _place(ctx, key, at["pos"], float(at["rot"])):
			t += rect.size.x + BuildingSnap.FILL_GAP
			key = pick(ctx, pool, imp, key)
		else:
			t += BuildingSnap.GRID * 2.0


## Kreuzungen: in jedem Viertel um die Kreuzung ein Eckgebäude, wenn eines passt.
static func _fill_corners(ctx: Dictionary) -> void:
	var corner_keys: Array[String] = ctx["corner"]
	if corner_keys.is_empty():
		return
	var bands: Array[BuildingSnap.Band] = ctx["bands"]
	var near := _box(ctx["area"]).grow(30.0)
	for junction: Dictionary in junctions(bands):
		var p: Vector2 = junction["p"]
		if not near.has_point(p):
			continue
		var d1: Vector2 = junction["d1"]
		var d2: Vector2 = junction["d2"]
		var reach: float = float(junction["half"]) + 8.0
		for s1: float in [1.0, -1.0]:
			for s2: float in [1.0, -1.0]:
				var spot := p + (d1 * s1 + d2 * s2).normalized() * reach
				_try_corner(ctx, spot, corner_keys)


static func _try_corner(ctx: Dictionary, spot: Vector2, corner_keys: Array[String]) -> void:
	var keys: Array[String] = corner_keys.duplicate()
	var rng: RandomNumberGenerator = ctx["rng"]
	var bands: Array[BuildingSnap.Band] = ctx["bands"]
	while not keys.is_empty():
		var key: String = keys.pop_at(rng.randi() % keys.size())
		var rect: Rect2 = (ctx["rects"] as Dictionary)[key]
		var s := BuildingSnap.snap_free(
			spot, rect, bands, ctx["taken"] as Array[PackedVector2Array]
		)
		if (
			bool(s.get("corner", false))
			and bool(s["free"])
			and _place(ctx, key, s["pos"], float(s["rot"]))
		):
			return


## Kreuzungen als {p, d1, d2, half}: Enden mit mindestens zwei nicht parallelen Bändern.
static func junctions(bands: Array[BuildingSnap.Band]) -> Array[Dictionary]:
	var found := {}
	for b: BuildingSnap.Band in bands:
		for end: int in 2:
			var p: Vector2 = b.a if end == 0 else b.b
			var q: Vector2 = b.b if end == 0 else b.a
			var id := Vector2i(roundi(p.x), roundi(p.y))
			var dir := (q - p).normalized()
			if not found.has(id):
				found[id] = {"p": p, "d1": dir, "d2": Vector2.ZERO, "half": b.half}
			elif (
				(found[id] as Dictionary)["d2"] == Vector2.ZERO
				and absf(dir.dot((found[id] as Dictionary)["d1"])) < 0.9
			):
				(found[id] as Dictionary)["d2"] = dir
				(found[id] as Dictionary)["half"] = maxf(
					b.half, float((found[id] as Dictionary)["half"])
				)
	var out: Array[Dictionary] = []
	for id: Vector2i in found:
		if (found[id] as Dictionary)["d2"] != Vector2.ZERO:
			out.append(found[id])
	return out


## Blockinneres: Raster mit Zufallsversatz, Front zur nächsten Straße, bevorzugt niedrige Modelle.
static func _fill_inner(ctx: Dictionary, box: Rect2) -> void:
	var bands: Array[BuildingSnap.Band] = ctx["bands"]
	if bands.is_empty():
		return
	var rng: RandomNumberGenerator = ctx["rng"]
	var pool: Array[String] = ctx["normal"]
	var last := ""
	var z := box.position.y
	while z < box.end.y:
		var x := box.position.x
		while x < box.end.x:
			var p := Vector2(x, z) + Vector2(rng.randf(), rng.randf()) * INNER_STEP * 0.5
			x += INNER_STEP
			if rng.randf() < INNER_SKIP or not Geometry2D.is_point_in_polygon(p, ctx["area"]):
				continue
			var n := BuildingSnap.nearest(p, bands)
			if float(n["dist"]) - bands[int(n["index"])].half < INNER_MARGIN:
				continue
			var away := (p - Vector2(n["foot"])).normalized()
			var key := pick(ctx, pool, 0.0, last)
			if _place(
				ctx,
				key,
				BuildingSnap.snap_to_grid(p),
				snappedf(rad_to_deg(atan2(away.x, away.y)), 0.1)
			):
				last = key
		z += INNER_STEP


## Höhe (aus dem Modell) und Eckgebäude-Merkmal je Modell für [method fill].
static func info_for(keys: Array[String]) -> Dictionary:
	var out := {}
	for key: String in keys:
		var h := 0.0
		var mesh := BuildingAssets.near_mesh(key)
		if mesh != null:
			h = mesh.get_aabb().size.y
		out[key] = {"h": h, "corner": BuildingCatalog.is_corner(key)}
	return out
