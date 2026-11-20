class_name BuildingSnap
extends RefCounted
## Raster für den Gebäude-Editor: Gebäude rasten mit der Front (lokal −Z) an der
## nächsten Straße ein, Vorderkante bündig an der Gehwegkante. Prüft Straßen und
## Überlappung und füllt Rechteck-Bereiche mit gewählten Modellen. Rein, testbar.

## Bis zu diesem Abstand von der Bandkante rastet ein Gebäude an der Straße ein (m).
const SNAP_DIST := 40.0
## Meter-Raster (entlang der Straße und frei mit Shift).
const GRID := 1.0
## Lücke zwischen zwei aufgefüllten Gebäuden (m).
const FILL_GAP := 1.0
## Höchstens so weit rutscht ein belegtes Gebäude entlang der Straße (m).
const SLIDE := 25.0
## So nah muss die zweite Straße an der Maus sein (Bandkante), für ein Eckhaus (m).
const CORNER_DIST := 25.0
## Mindestwinkel zwischen den beiden Straßen für ein Eckhaus (Grad).
const CORNER_MIN_ANGLE := 50.0
## Magnet: höchstens so weit (m) rückt ein Gebäude entlang der Straße ins Eck.
const CORNER_SNAP := 6.0


## Straßenabschnitt: Mittellinie a-b, halbe Breite Fahrbahn + Gehweg.
class Band:
	var a: Vector2
	var b: Vector2
	var half: float

	func _init(from: Vector2, to: Vector2, half_width: float) -> void:
		a = from
		b = to
		half = half_width


## Abschnitte aller Straßenkanten von [graph] (xz).
static func bands_of(graph: StreetGraph) -> Array[Band]:
	var out: Array[Band] = []
	for e: StreetGraph.Edge in graph.edges:
		var half := StreetGraph.band_half(e.cls)
		for i: int in e.points.size() - 1:
			var p := e.points[i]
			var q := e.points[i + 1]
			out.append(Band.new(Vector2(p.x, p.z), Vector2(q.x, q.z), half))
	return out


static func snap_to_grid(p: Vector2, step: float = GRID) -> Vector2:
	return Vector2(snappedf(p.x, step), snappedf(p.y, step))


## Nächster Abschnitt: {"index", "foot", "dist"}; index −1 ohne Abschnitte.
static func nearest(p: Vector2, bands: Array[Band]) -> Dictionary:
	var best := {"index": -1, "foot": p, "dist": INF}
	for i: int in bands.size():
		var f := Geometry2D.get_closest_point_to_segment(p, bands[i].a, bands[i].b)
		var d := p.distance_to(f)
		if d < float(best["dist"]):
			best = {"index": i, "foot": f, "dist": d}
	return best


## Lage zu Mauspunkt [p]: {"pos", "rot", "snapped"}.
static func snap(p: Vector2, rect: Rect2, bands: Array[Band]) -> Dictionary:
	var n := nearest(p, bands)
	var i: int = n["index"]
	if i < 0 or float(n["dist"]) - bands[i].half > SNAP_DIST:
		return {"pos": snap_to_grid(p), "rot": 0.0, "snapped": false}
	var band := bands[i]
	var d := (band.b - band.a).normalized()
	var t := snappedf((Vector2(n["foot"]) - band.a).dot(d), GRID)
	return front_at(band, t, p, rect)


## Lage an Strecke [t] entlang [band], auf der Seite von Punkt [side].
static func front_at(band: Band, t: float, side: Vector2, rect: Rect2) -> Dictionary:
	var d := (band.b - band.a).normalized()
	var foot := band.a + d * t
	var nrm := d.orthogonal()
	if nrm.dot(side - foot) < 0.0:
		nrm = -nrm
	var pos := foot + nrm * (band.half - rect.position.y + 0.1)
	return {"pos": pos, "rot": rad_to_deg(atan2(nrm.x, nrm.y)), "snapped": true}


## Eckhaus: richtet bei einer zweiten, nahen Straße die Seitenfläche am Band j aus.
static func corner(p: Vector2, rect: Rect2, bands: Array[Band], s: Dictionary) -> Dictionary:
	if not bool(s.get("snapped", false)):
		return s.duplicate()
	var ni: Dictionary = nearest(p, bands)
	var i: int = int(ni["index"])
	if i < 0:
		return s.duplicate()
	var di: Vector2 = (bands[i].b - bands[i].a).normalized()
	var best_j := -1
	var best_dist := INF
	for k: int in bands.size():
		if k == i:
			continue
		var footk: Vector2 = Geometry2D.get_closest_point_to_segment(p, bands[k].a, bands[k].b)
		var dk: float = p.distance_to(footk)
		if dk - bands[k].half >= CORNER_DIST:
			continue
		var dj: Vector2 = (bands[k].b - bands[k].a).normalized()
		if absf(di.dot(dj)) > cos(deg_to_rad(CORNER_MIN_ANGLE)):
			continue
		if dk < best_dist:
			best_dist = dk
			best_j = k
	if best_j < 0:
		return s.duplicate()
	var j: int = best_j
	var band_j: Band = bands[j]
	var pos: Vector2 = s["pos"] as Vector2
	var rot: float = float(s["rot"])
	var a: float = deg_to_rad(rot)
	var u: Vector2 = Vector2(cos(a), -sin(a))
	var w: Vector2 = Vector2(sin(a), cos(a))
	var foot_j: Vector2 = Geometry2D.get_closest_point_to_segment(pos, band_j.a, band_j.b)
	var nrm_j: Vector2
	var diff: Vector2 = pos - foot_j
	if diff.length() > 0.0:
		nrm_j = diff.normalized()
	else:
		nrm_j = (band_j.b - band_j.a).normalized().orthogonal()
	var side_plus: bool = u.dot(foot_j - pos) > 0.0
	var x_side: float = rect.end.x if side_plus else rect.position.x
	var target: float = band_j.half + 0.1
	var corners: Array[Vector2] = [
		pos + x_side * u + rect.position.y * w,
		pos + x_side * u + rect.end.y * w,
	]
	var dists: Array[float] = []
	for c: Vector2 in corners:
		dists.append((c - foot_j).dot(nrm_j))
	var min_idx := 0
	if dists[1] < dists[0]:
		min_idx = 1
	var dist0: float = dists[min_idx]
	var denom: float = u.dot(nrm_j)
	if absf(denom) < 1e-9:
		return s.duplicate()
	var delta: float = (target - dist0) / denom
	if absf(delta) > CORNER_SNAP:
		return s.duplicate()
	var new_pos: Vector2 = pos + delta * u
	var out: Dictionary = s.duplicate()
	out["pos"] = new_pos
	out["corner"] = true
	return out


## Wie [method snap], aber ist die Lage belegt (Kreuzung, Nachbar), rutscht das
## Gebäude entlang der Straße bis [constant SLIDE] m zur nächsten freien Stelle.
## Ergebnis zusätzlich mit "free".
static func snap_free(
	p: Vector2, rect: Rect2, bands: Array[Band], taken: Array[PackedVector2Array], turn: float = 0.0
) -> Dictionary:
	var s := snap(p, rect, bands)
	var sc := corner(p, rect, bands, s)
	var has_corner := bool(sc.get("corner", false))
	sc["rot"] = fposmod(float(sc["rot"]) + turn, 360.0)
	sc["free"] = is_free(footprint(sc["pos"], sc["rot"], rect), bands, taken)
	if has_corner and sc["free"]:
		return sc
	s["rot"] = fposmod(float(s["rot"]) + turn, 360.0)
	s["free"] = is_free(footprint(s["pos"], s["rot"], rect), bands, taken)
	if s["free"] or not s["snapped"]:
		return s
	var band := bands[int(nearest(p, bands)["index"])]
	var d := (band.b - band.a).normalized()
	var t := snappedf((Vector2(s["pos"]) - band.a).dot(d), GRID)
	for k: int in range(1, int(SLIDE / GRID) + 1):
		for sign: float in [1.0, -1.0]:
			var cand := front_at(band, t + sign * k * GRID, p, rect)
			cand["rot"] = fposmod(float(cand["rot"]) + turn, 360.0)
			if is_free(footprint(cand["pos"], cand["rot"], rect), bands, taken):
				cand["free"] = true
				return cand
	return s


static func rotate_step(rot: float, step: float = 90.0) -> float:
	return fposmod(rot + step, 360.0)


## Grundriss in Welt-xz für Lage [pos]/[rot] und Modell-Rechteck [rect].
static func footprint(pos: Vector2, rot: float, rect: Rect2) -> PackedVector2Array:
	var entry := {"x": pos.x, "z": pos.y, "rot": rot}
	return BuildingOverrides.footprint_of(BuildingOverrides.transform_of(entry), rect)


## true, wenn [poly] in ein Straßenband (Fahrbahn + Gehweg) ragt.
static func collides(poly: PackedVector2Array, bands: Array[Band]) -> bool:
	var box := Rect2(poly[0], Vector2.ZERO)
	for v: Vector2 in poly:
		box = box.expand(v)
	for band: Band in bands:
		if not _far_from_box(band, box) and _hits(poly, band):
			return true
	return false


static func _far_from_box(band: Band, box: Rect2) -> bool:
	var c := box.get_center()
	var f := Geometry2D.get_closest_point_to_segment(c, band.a, band.b)
	return f.distance_to(c) > band.half + box.size.length()


static func _hits(poly: PackedVector2Array, band: Band) -> bool:
	var lim := band.half - 0.05
	for i: int in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		if _seg_dist(p, q, band.a, band.b) < lim:
			return true
	return Geometry2D.is_point_in_polygon(band.a, poly)


## Kleinster Abstand zweier Strecken.
static func _seg_dist(p: Vector2, q: Vector2, a: Vector2, b: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(p, q, a, b) != null:
		return 0.0
	return minf(
		minf(
			Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p),
			Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q)
		),
		minf(
			Geometry2D.get_closest_point_to_segment(a, p, q).distance_to(a),
			Geometry2D.get_closest_point_to_segment(b, p, q).distance_to(b)
		)
	)


## Gültig: ragt nicht auf die Straße und überlappt nichts aus [taken].
static func is_free(
	poly: PackedVector2Array, bands: Array[Band], taken: Array[PackedVector2Array]
) -> bool:
	return not collides(poly, bands) and not GlbPlacement.overlaps(poly, taken)


## Füllt die Straßenränder im Polygon [area] (xz) reihum mit [keys] ([rects]: key -> Rect2).
## [taken] wird um die neuen Grundrisse ergänzt. Rückgabe: Einträge {key,x,z,rot}.
static func fill(
	area: PackedVector2Array,
	keys: Array[String],
	rects: Dictionary,
	bands: Array[Band],
	taken: Array[PackedVector2Array]
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if keys.is_empty():
		return out
	var turn := [0]
	var box := Rect2(area[0], Vector2.ZERO)
	for v: Vector2 in area:
		box = box.expand(v)
	for band: Band in bands:
		if not _touches(band, box):
			continue
		var nrm := (band.b - band.a).normalized().orthogonal()
		var mid := (band.a + band.b) * 0.5
		for side: Vector2 in [mid + nrm, mid - nrm]:
			_fill_side(band, side, area, keys, rects, bands, taken, out, turn)
	return out


static func _touches(band: Band, area: Rect2) -> bool:
	var grown := area.grow(band.half + SNAP_DIST)
	return grown.has_point(band.a) or grown.has_point(band.b)


static func _fill_side(
	band: Band,
	side: Vector2,
	area: PackedVector2Array,
	keys: Array[String],
	rects: Dictionary,
	bands: Array[Band],
	taken: Array[PackedVector2Array],
	out: Array[Dictionary],
	turn: Array
) -> void:
	var length := band.a.distance_to(band.b)
	var t := 0.0
	while t < length:
		var key := keys[int(turn[0]) % keys.size()]
		var rect: Rect2 = rects[key]
		var at := front_at(band, t + rect.size.x * 0.5, side, rect)
		var pos: Vector2 = at["pos"]
		var poly := footprint(pos, float(at["rot"]), rect)
		if Geometry2D.is_point_in_polygon(pos, area) and is_free(poly, bands, taken):
			taken.append(poly)
			out.append({"key": key, "x": pos.x, "z": pos.y, "rot": float(at["rot"])})
			turn[0] = int(turn[0]) + 1
			t += rect.size.x + FILL_GAP
		else:
			t += GRID * 2.0
