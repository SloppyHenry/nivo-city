class_name SegmentProfile
extends RefCounted
## Stored longitudinal profile of a map segment (`profil` in `karte.json`): list of
## [code][s, y][/code] with s = distance from node `a` along the polyline in m and y the
## absolute street height. A segment with a valid profile keeps its heights; without one
## (old maps, new streets) [TerrainFollow] computes them. `profil_hand` marks heights
## the player set (raised/lowered while building); terrain generation keeps only those.

const KEY := "profil"
const HAND := "profil_hand"
## Largest difference between the stored and the real line length in m.
const LENGTH_TOL := 0.5
## Height rounding in the file (1 mm).
const ROUND := 0.001


## Validation errors of value [param prof] (German, empty = fine).
static func errors(prof: Variant, max_points: int) -> Array[String]:
	var err: Array[String] = []
	if not prof is Array or (prof as Array).size() > max_points:
		err.append("profil: Liste erwartet (höchstens %d)" % max_points)
		return err
	for e: Variant in prof as Array:
		if not e is Array or (e as Array).size() != 2:
			err.append("profil: [s, y] erwartet")
			break
		if not (e[0] is float or e[0] is int) or not (e[1] is float or e[1] is int):
			err.append("profil: [s, y] erwartet")
			break
	return err


## Is [param prof] (value of `profil`) usable for a line of length [param total]?
static func valid(prof: Variant, total: float) -> bool:
	if not prof is Array or (prof as Array).size() < 2:
		return false
	var arr: Array = prof
	var last := -INF
	for e: Variant in arr:
		if not e is Array or (e as Array).size() < 2:
			return false
		if float(e[0]) < last:
			return false
		last = float(e[0])
	return absf(float(arr[0][0])) < 1e-3 and absf(last - total) <= LENGTH_TOL


## Height at station [param s] (linear between the entries, scaled to [param total]).
static func y_at(prof: Array, s: float, total: float = -1.0) -> float:
	var k := 1.0
	if total > 0.0 and float(prof[prof.size() - 1][0]) > 1e-6:
		k = float(prof[prof.size() - 1][0]) / total
	var t := s * k
	for i: int in prof.size() - 1:
		var s0 := float(prof[i][0])
		var s1 := float(prof[i + 1][0])
		if t <= s1 or i == prof.size() - 2:
			var u := clampf((t - s0) / maxf(s1 - s0, 1e-6), 0.0, 1.0)
			return lerpf(float(prof[i][1]), float(prof[i + 1][1]), u)
	return float(prof[0][1])


## Line [param line] (xz) with the heights of [param prof]: every vertex plus every
## profile station as a point.
static func apply(line: PackedVector2Array, prof: Array) -> Array[Vector3]:
	var total := length(line)
	var cuts := {}
	var acc := 0.0
	for i: int in line.size():
		if i > 0:
			acc += line[i - 1].distance_to(line[i])
		cuts[acc] = line[i]
	var k := total / maxf(float(prof[prof.size() - 1][0]), 1e-6)
	for e: Array in prof:
		var s := float(e[0]) * k
		if s > 1e-3 and s < total - 1e-3 and not _near(cuts, s):
			cuts[s] = point_at(line, s)
	var keys := cuts.keys()
	keys.sort()
	var out: Array[Vector3] = []
	for s: float in keys:
		var p: Vector2 = cuts[s]
		out.append(Vector3(p.x, y_at(prof, s, total), p.y))
	return out


static func _near(cuts: Dictionary, s: float) -> bool:
	for c: float in cuts:
		if absf(c - s) < 0.05:
			return true
	return false


## Profile of the points [param pts] (x, y, z) as a list [code][s, y][/code].
static func from_points(pts: Array[Vector3]) -> Array:
	var out: Array = []
	var s := 0.0
	for i: int in pts.size():
		if i > 0:
			s += Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z).length()
		out.append([snappedf(s, ROUND), snappedf(pts[i].y, ROUND)])
	return out


## Splits [param prof] at station [param s]: [first part, second part (starting at 0)].
static func split(prof: Array, s: float) -> Array:
	var y := y_at(prof, s)
	var first: Array = []
	var second: Array = [[0.0, y]]
	for e: Array in prof:
		var es := float(e[0])
		if es < s - 1e-3:
			first.append(e.duplicate())
		elif es > s + 1e-3:
			second.append([snappedf(es - s, ROUND), e[1]])
	first.append([snappedf(s, ROUND), snappedf(y, ROUND)])
	return [first, second]


## A segment with profile [param seg] (polyline [param line]) is split at [param q] on its
## piece [param j]: [param parts] (first, second) get their profile parts and [param node]
## the height at [param q]. Without a valid profile the parts have none either.
static func split_segment(
	seg: Dictionary, parts: Array, line: PackedVector2Array, j: int, q: Vector2, node: Dictionary
) -> void:
	for d: Dictionary in parts:
		d.erase(KEY)
	var total := length(line)
	if not valid(seg.get(KEY), total):
		return
	var s := length(line.slice(0, j + 1)) + line[j].distance_to(q)
	var prof: Array = seg[KEY]
	s *= float(prof[prof.size() - 1][0]) / maxf(total, 1e-6)
	var cut := split(prof, s)
	parts[0][KEY] = cut[0]
	parts[1][KEY] = cut[1]
	if not node.is_empty():
		node["y"] = float(cut[1][0][1])


## Removes all computed profiles of [param map] (new terrain); those set by hand stay.
static func clear_auto(map: MapData) -> void:
	for s: Dictionary in map.segments:
		if s.has(KEY) and s.get(HAND, false) != true:
			s.erase(KEY)


## Length of the polyline [param line].
static func length(line: PackedVector2Array) -> float:
	var s := 0.0
	for i: int in line.size() - 1:
		s += line[i].distance_to(line[i + 1])
	return s


## Point at distance [param s] along [param line].
static func point_at(line: PackedVector2Array, s: float) -> Vector2:
	var acc := 0.0
	for i: int in line.size() - 1:
		var l := line[i].distance_to(line[i + 1])
		if acc + l >= s and l > 1e-9:
			return line[i].lerp(line[i + 1], (s - acc) / l)
		acc += l
	return line[line.size() - 1]


## Writes the heights of [param plan] (lines with [member StreetPlanData.Poly.seg]) into
## [param map]: `profil`, node `y` and the y of the inner points.
static func store(map: MapData, plan: StreetPlanData) -> void:
	var nodes := {}
	for n: Dictionary in map.nodes:
		nodes[int(n["id"])] = n
	for poly: StreetPlanData.Poly in plan.roads + plan.tracks:
		if poly.seg < 0 or poly.seg >= map.segments.size() or poly.points.size() < 2:
			continue
		var seg: Dictionary = map.segments[poly.seg]
		var prof := from_points(poly.points)
		seg[KEY] = prof
		var total := float(prof[prof.size() - 1][0])
		var acc := 0.0
		var last := Vector2(poly.points[0].x, poly.points[0].z)
		for q: Array in seg["points"]:
			acc += last.distance_to(Vector2(float(q[0]), float(q[1])))
			last = Vector2(float(q[0]), float(q[1]))
			q[2] = snappedf(y_at(prof, acc, total), ROUND)
		for end: Array in [[seg["a"], 0], [seg["b"], prof.size() - 1]]:
			if nodes.has(int(end[0])):
				nodes[int(end[0])]["y"] = float(prof[end[1]][1])
