class_name MapCheck
extends RefCounted
## „Spielbereit?“-Prüfung (B6): Fehler blockieren, Warnungen nicht; rein über [MapData].

const NEAR_START := 30.0
const START_MAX_DIST := 40.0
const CUL_SAC_NEAR := 30.0
const MIN_HOUSES := 20
const DEFAULT_GRADE := 0.12
const STEEP_FACTOR := 1.5


## Alle Befunde: {id, severity, text, where}; `where` ist Vector2.INF ohne Ort.
static func run(map: MapData, generated_count: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if map == null:
		_note(out, &"datei", &"fehler", "Keine Karte geladen.")
		return out
	var err := MapValidator.validate(MapCodec.to_dict(map))
	if not err.is_empty():
		var text := "Karte ungültig: %s" % err[0]
		_note(out, &"datei", &"fehler", text)
		_note(out, &"ungueltig", &"fehler", text)
	var idx := MapGeometry.node_index(map)
	var ps := map.player_start
	var start := Vector2(float(ps.get("x", 0.0)), float(ps.get("z", 0.0)))
	if not _has_start(map, start):
		_note(out, &"kein_start", &"fehler", "Kein Start an einer Straße.", start)
	_check_components(map, idx, start, out)
	_check_grades(map, idx, out)
	_check_dead_ends(map, idx, out)
	if map.buildings_placed.size() + maxi(generated_count, 0) < MIN_HOUSES:
		_note(out, &"zu_wenig_haeuser", &"warnung", "Zu wenig Häuser: unter %d." % MIN_HOUSES)
	var budget := MapBudget.measure(map, generated_count)
	var pct := float(budget["werte"].get("gesamt", 0.0))
	if pct > MapBudget.ERROR_PERCENT:
		_note(out, &"budget", &"fehler", "Budget überschritten: %s" % budget["text"])
	elif pct >= MapBudget.WARN_PERCENT:
		_note(out, &"budget", &"warnung", "Budget knapp: %s" % budget["text"])
	return out


static func _note(
	out: Array[Dictionary], id: StringName, sev: StringName, text: String, where := Vector2.INF
) -> void:
	out.append({"id": id, "severity": sev, "text": text, "where": where})


static func has_errors(list: Array[Dictionary]) -> bool:
	for e: Dictionary in list:
		if e.get("severity") == &"fehler":
			return true
	return false


## Start ist gesetzt (Kennzeichen `gesetzt` oder abseits des Platzhalters); sonst Straßennähe.
static func _has_start(map: MapData, start: Vector2) -> bool:
	if bool(map.player_start.get("gesetzt", false)):
		return true
	var rot := absf(float(map.player_start.get("rot", 0.0)))
	var placeholder := start.is_equal_approx(Vector2.ZERO) and rot < 0.001
	var near := _nearest(map, start)
	if near.is_empty():
		return false
	var dist: float = (near["pos"] as Vector2).distance_to(start)
	return dist <= (NEAR_START if placeholder else START_MAX_DIST)


## Befahrbare Segmente sind Straßen oder Brücken (keine Gleise/Parkwege).
static func _drivable(seg: Dictionary) -> bool:
	return str(seg.get("kind", "")) in ["strasse", "bruecke"]


## Nächster Punkt einer befahrbaren Straße (auch Brücke) zu [p].
static func _nearest(map: MapData, p: Vector2) -> Dictionary:
	var idx := MapGeometry.node_index(map)
	var best: Dictionary = {}
	var best_d := INF
	for seg: Dictionary in map.segments:
		if not _drivable(seg):
			continue
		var line := MapGeometry.polyline(seg, idx)
		for i: int in range(line.size() - 1):
			var a := line[i]
			var b := line[i + 1]
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var d := q.distance_squared_to(p)
			if d < best_d and a.distance_squared_to(b) > 0.0001:
				best_d = d
				best = {"pos": q}
	return best


static func _check_components(
	map: MapData, idx: Dictionary, start: Vector2, out: Array[Dictionary]
) -> void:
	var parent: Dictionary = {}
	var ordered: Array[Dictionary] = _unite_polylines(map, idx, parent)
	var groups: Dictionary = {}
	var best_root := ""
	var best_count := 0
	for item: Dictionary in ordered:
		var root := _find(parent, str(item["root"]))
		groups[root] = int(groups.get(root, 0)) + 1
		if int(groups[root]) > best_count:
			best_count = int(groups[root])
			best_root = root
	if groups.size() < 2:
		return
	var start_root := _root_near(map, parent, start)
	for item: Dictionary in ordered:
		var root := _find(parent, str(item["root"]))
		if root == start_root:
			continue
		if root == best_root and not start_root.is_empty():
			continue
		var p: Array[Vector2] = item["points"]
		var where := p[p.size() / 2] if p.size() > 0 else Vector2.INF
		_note(out, &"getrennte_teile", &"fehler", "Abgetrenntes Straßenstück.", where)
		return


## Straßen zu Komponenten verbinden: gleiche Knotenpunkte und echte Kreuzungen.
static func _unite_polylines(
	map: MapData, idx: Dictionary, parent: Dictionary
) -> Array[Dictionary]:
	var ordered: Array[Dictionary] = []
	var grid: Dictionary = {}
	var seen_edges: Dictionary = {}
	for seg: Dictionary in map.segments:
		if not _drivable(seg):
			continue
		var line := MapGeometry.polyline(seg, idx)
		if line.size() < 2:
			continue
		var keys: Array[String] = []
		for p: Vector2 in line:
			keys.append(_ensure(parent, _point_key(p)))
		for j: int in range(keys.size() - 1):
			_union(parent, keys[j], keys[j + 1])
			_index_edge(grid, seen_edges, line[j], line[j + 1])
		var pts: Array[Vector2] = []
		for p: Vector2 in line:
			pts.append(p)
		ordered.append({"root": keys[0], "points": pts})
	_unite_crossings(grid, parent)
	return ordered


static func _point_key(p: Vector2) -> String:
	return "%d:%d" % [roundi(p.x * 10.0), roundi(p.y * 10.0)]


## Räumliches Gitter: nur nahe Kantenpaar-Kandidaten statt aller Straßenpaare.
static func _index_edge(grid: Dictionary, seen: Dictionary, a: Vector2, b: Vector2) -> void:
	var ka := _point_key(a)
	var kb := _point_key(b)
	var sig := (ka + "|" + kb) if ka < kb else (kb + "|" + ka)
	if seen.has(sig):
		return
	seen[sig] = true
	var cell := 16.0
	var x0 := floori((minf(a.x, b.x) - 1.0) / cell)
	var x1 := floori((maxf(a.x, b.x) + 1.0) / cell)
	var y0 := floori((minf(a.y, b.y) - 1.0) / cell)
	var y1 := floori((maxf(a.y, b.y) + 1.0) / cell)
	for x: int in range(x0, x1 + 1):
		for y: int in range(y0, y1 + 1):
			var key := "%d:%d" % [x, y]
			if not grid.has(key):
				grid[key] = []
			(grid[key] as Array).append({"a": a, "b": b})


static func _unite_crossings(grid: Dictionary, parent: Dictionary) -> void:
	for cell_key: String in grid:
		var edges: Array = grid[cell_key]
		for i: int in edges.size():
			for j: int in range(i + 1, edges.size()):
				var e: Dictionary = edges[i]
				var f: Dictionary = edges[j]
				if _touch(e["a"], e["b"], f["a"], f["b"]):
					_union(parent, _point_key(e["a"]), _point_key(f["a"]))


static func _touch(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var p := Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c)
	return (
		_intersect(a, b, c, d)
		or p <= 0.5
		or (Geometry2D.get_closest_point_to_segment(a, c, d).distance_to(a) <= 0.5)
	)


static func _intersect(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var r := b - a
	var s := d - c
	var denom := r.x * s.y - r.y * s.x
	if absf(denom) < 1e-9:
		return false
	var t := ((c - a).x * s.y - (c - a).y * s.x) / denom
	var u := ((c - a).x * r.y - (c - a).y * r.x) / denom
	return t >= -1e-4 and t <= 1.0001 and u >= -1e-4 and u <= 1.0001


static func _find(parent: Dictionary, x: String) -> String:
	var v := x
	while str(parent[v]) != v:
		v = str(parent[v])
	return v


static func _ensure(parent: Dictionary, key: String) -> String:
	if not parent.has(key):
		parent[key] = key
	return key


static func _union(parent: Dictionary, a: String, b: String) -> void:
	var ra := _find(parent, a)
	var rb := _find(parent, b)
	if ra != rb:
		parent[rb] = ra


## Komponente des Startpunkts, falls eine Straße in Reichweite liegt.
static func _root_near(map: MapData, parent: Dictionary, start: Vector2) -> String:
	var near := _nearest(map, start)
	if near.is_empty():
		return ""
	var pos: Vector2 = near["pos"]
	return _find(parent, _ensure(parent, _point_key(pos)))


static func _check_grades(map: MapData, idx: Dictionary, out: Array[Dictionary]) -> void:
	var limit := DEFAULT_GRADE
	if not map.max_grade.is_empty() and map.max_grade[0] > 0.0:
		limit = map.max_grade[0]
	var heights: Dictionary = {}
	for n: Dictionary in map.nodes:
		heights[int(n["id"])] = float(n.get("y", 0.0))
	var worst := 0.0
	var where := Vector2.INF
	for seg: Dictionary in map.segments:
		if not _drivable(seg):
			continue
		var line := MapGeometry.polyline(seg, idx)
		var ys: Array[float] = [float(heights.get(int(seg["a"]), 0.0))]
		for pt: Array in seg.get("points", []):
			ys.append(float(pt[2]))
		ys.append(float(heights.get(int(seg["b"]), 0.0)))
		if ys.size() != line.size():
			continue
		var grade := 0.0
		for i: int in line.size() - 1:
			var dy := absf(ys[i + 1] - ys[i])
			var run := line[i].distance_to(line[i + 1])
			if run > 0.0001:
				grade = maxf(grade, dy / run)
		if grade <= limit or grade <= worst:
			continue
		worst = grade
		where = line[line.size() / 2] if line.size() > 0 else Vector2.INF
	if worst > 0.0:
		var sev := &"warnung" if worst <= limit * STEEP_FACTOR else &"fehler"
		var text := "Steigung %.1f %% > Grenze." % (worst * 100.0)
		_note(out, &"zu_steil", sev, text, where)


static func _check_dead_ends(map: MapData, idx: Dictionary, out: Array[Dictionary]) -> void:
	var degree: Dictionary = {}
	for seg: Dictionary in map.segments:
		if not _drivable(seg):
			continue
		for key: String in ["a", "b"]:
			var a := int(seg.get(key, -1))
			degree[a] = int(degree.get(a, 0)) + 1
	var count := 0
	var first := Vector2.INF
	for key: int in degree:
		if int(degree[key]) != 1 or not idx.has(key):
			continue
		var p: Vector2 = idx[key]
		if _near(p, map.gates) or _near(p, map.cul_de_sacs):
			continue
		count += 1
		if is_inf(first.x):
			first = p
	if count > 0:
		_note(out, &"sackgassen", &"warnung", "%d Sackgassen" % count, first)


static func _near(p: Vector2, items: Array[Dictionary]) -> bool:
	for g: Dictionary in items:
		if Vector2(float(g.get("x", 0.0)), float(g.get("z", 0.0))).distance_to(p) < CUL_SAC_NEAR:
			return true
	return false
