class_name RoadEdit
extends RefCounted
## Bearbeitung des Straßennetzes in den Kartendaten ([MapData]): Knoten und Segmente
## anlegen, an einem Punkt teilen, abreißen, Typ wechseln. Rein auf Daten, keine Nodes.
## Kreuzungen entstehen beim Bauen des Netzes von selbst; geteilt wird nur dort,
## wo ein neues Ende auf einer bestehenden Straße liegt (Einrasten).

## Näher als das (m) gilt ein Punkt als derselbe Knoten.
const NODE_TOL := 0.75
## Straßenarten, die der Straßenbau bearbeitet.
const KINDS: Array[String] = ["strasse", "parkweg"]


## Segmentart (`kind`) zur Klasse: Wege sind „parkweg“, alles andere „strasse“.
static func kind_of(cls: String) -> String:
	return "parkweg" if MapPlan.PARK_CLASSES.has(cls) else "strasse"


## Knoten-Position (xz) zu [id]; null ohne Knoten.
static func node_pos(map: MapData, id: int) -> Variant:
	for n: Dictionary in map.nodes:
		if int(n["id"]) == id:
			return Vector2(float(n["x"]), float(n["z"]))
	return null


## ID des Knotens bei [p] (innerhalb [tol]); -1 ohne.
static func node_at(map: MapData, p: Vector2, tol: float = NODE_TOL) -> int:
	var best := -1
	var best_d := tol
	for n: Dictionary in map.nodes:
		var d := Vector2(float(n["x"]), float(n["z"])).distance_to(p)
		if d <= best_d:
			best_d = d
			best = int(n["id"])
	return best


static func _next_id(list: Array[Dictionary]) -> int:
	var m := -1
	for d: Dictionary in list:
		m = maxi(m, int(d["id"]))
	return m + 1


## Neuer Knoten bei [p] (oder der vorhandene dort); liefert die ID.
static func add_node(map: MapData, p: Vector2) -> int:
	var have := node_at(map, p)
	if have >= 0:
		return have
	var id := _next_id(map.nodes)
	map.nodes.append({"id": id, "x": snappedf(p.x, 0.0001), "z": snappedf(p.y, 0.0001), "y": 0.0})
	return id


static func segment_by_id(map: MapData, id: int) -> Dictionary:
	for s: Dictionary in map.segments:
		if int(s["id"]) == id:
			return s
	return {}


## Teilt das Segment [seg_id] bei [p] (Fußpunkt auf seiner Linie) und liefert die ID des
## Knotens dort. Liegt [p] an einem Ende, ist es dieser Knoten; sonst werden zwei Segmente.
static func split_at(map: MapData, seg_id: int, p: Vector2) -> int:
	var seg := segment_by_id(map, seg_id)
	if seg.is_empty():
		return -1
	var idx := MapGeometry.node_index(map)
	var line := MapGeometry.polyline(seg, idx)
	var found := _foot(line, p)
	var j: int = found[1]
	var q: Vector2 = found[0]
	if q.distance_to(line[0]) <= NODE_TOL:
		return int(seg["a"])
	if q.distance_to(line[line.size() - 1]) <= NODE_TOL:
		return int(seg["b"])
	var inner: Array = seg["points"]
	var skip := 0  # 1: q fällt auf den inneren Punkt j und wird zum Knoten
	if j + 1 < line.size() - 1 and q.distance_to(line[j + 1]) <= NODE_TOL:
		q = line[j + 1]
		skip = 1
	var n := add_node(map, q)
	var first := seg.duplicate(true)
	var second := seg.duplicate(true)
	first["b"] = n
	first["points"] = inner.slice(0, j)
	second["id"] = _next_id(map.segments)
	second["a"] = n
	second["points"] = inner.slice(j + skip, inner.size())
	map.segments[map.segments.find(seg)] = first
	map.segments.append(second)
	return n


## Fußpunkt von [p] auf der Linie [line]: [Punkt, Index des Teilstücks].
static func _foot(line: PackedVector2Array, p: Vector2) -> Array:
	var best := line[0]
	var best_j := 0
	var best_d := INF
	for j: int in line.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, line[j], line[j + 1])
		if q.distance_squared_to(p) < best_d:
			best_d = q.distance_squared_to(p)
			best = q
			best_j = j
	return [best, best_j]


## Legt ein Segment von Knoten [a] nach [b] mit inneren Punkten [inner] (xz) an; ID.
static func add_segment(
	map: MapData,
	a: int,
	b: int,
	inner: PackedVector2Array,
	cls: String,
	kind: String = "strasse",
	ys: PackedFloat32Array = PackedFloat32Array()
) -> int:
	var pts: Array = []
	for i: int in inner.size():
		var y := ys[i] if i < ys.size() else 0.0
		pts.append([snappedf(inner[i].x, 0.0001), snappedf(inner[i].y, 0.0001), snappedf(y, 0.001)])
	var id := _next_id(map.segments)
	map.segments.append(
		{"id": id, "a": a, "b": b, "class": cls, "kind": kind, "name": "", "points": pts}
	)
	return id


## Baut eine Polylinie [line] (xz, Enden eingerastet) als Segment ein: Enden auf
## Knoten oder auf Straßen (dann wird dort geteilt). Liefert {"seg": ID, "lines": [Linien]}
## mit allen geänderten Linien (für den Teil-Neubau); leer, wenn zu kurz.
static func add_polyline(
	map: MapData,
	line: PackedVector2Array,
	cls: String,
	ys: PackedFloat32Array = PackedFloat32Array()
) -> Dictionary:
	if line.size() < 2:
		return {}
	var lines: Array = [line]
	var ends: Array[int] = []
	for p: Vector2 in [line[0], line[line.size() - 1]]:
		ends.append(_end_node(map, p, lines))
	if ends[0] == ends[1]:
		return {}
	var inner := line.slice(1, line.size() - 1)
	var inner_y := ys.slice(1, line.size() - 1) if ys.size() == line.size() else ys
	var spots: Array = crossings(map, line)
	spots.append(line[0])
	spots.append(line[line.size() - 1])
	var id := add_segment(map, ends[0], ends[1], inner, cls, kind_of(cls), inner_y)
	return {
		"seg": id,
		"lines": lines,
		"spots": spots,
		"add": [{"line": line, "cls": cls, "ys": ys}],
	}


## Knoten für ein Linienende: vorhandener Knoten, Teilung einer Straße oder neuer Knoten.
static func _end_node(map: MapData, p: Vector2, lines: Array) -> int:
	var have := node_at(map, p)
	if have >= 0:
		return have
	var hit := nearest_segment(map, p, NODE_TOL * 2.0)
	if hit.is_empty():
		return add_node(map, p)
	var idx := MapGeometry.node_index(map)
	lines.append(MapGeometry.polyline(hit["seg"], idx))
	return split_at(map, int(hit["seg"]["id"]), p)


## Nächstes Straßensegment (Art strasse/parkweg) zu [p] innerhalb [max_d]:
## {"seg": Segment, "pos": Fußpunkt, "dist": Abstand}; leer ohne Treffer.
static func nearest_segment(map: MapData, p: Vector2, max_d: float) -> Dictionary:
	var idx := MapGeometry.node_index(map)
	var best := {}
	var best_d := max_d
	for seg: Dictionary in map.segments:
		if not KINDS.has(str(seg["kind"])):
			continue
		var line := MapGeometry.polyline(seg, idx)
		for j: int in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[j], line[j + 1])
			var d := q.distance_to(p)
			if d <= best_d:
				best_d = d
				best = {"seg": seg, "pos": q, "dist": d}
	return best


## Reißt das Segment [seg_id] ab; Knoten ohne Segment verschwinden. Liefert dessen Linie.
static func remove_segment(map: MapData, seg_id: int) -> Dictionary:
	var seg := segment_by_id(map, seg_id)
	if seg.is_empty():
		return {}
	var line := MapGeometry.polyline(seg, MapGeometry.node_index(map))
	map.segments.erase(seg)
	_drop_orphans(map)
	return {"lines": [line], "erase": [{"line": line, "cls": str(seg["class"])}]}


static func _drop_orphans(map: MapData) -> void:
	var used := {}
	for s: Dictionary in map.segments:
		used[int(s["a"])] = true
		used[int(s["b"])] = true
	var keep: Array[Dictionary] = []
	for n: Dictionary in map.nodes:
		if used.has(int(n["id"])):
			keep.append(n)
	map.nodes = keep


## Wechselt Klasse des Segments [seg_id] (z. B. "MAIN"); Linie als geändert zurück.
static func set_class(map: MapData, seg_id: int, cls: String) -> Dictionary:
	var seg := segment_by_id(map, seg_id)
	if seg.is_empty() or not StreetPlanData.CLASS_NAMES.has(cls) or str(seg["class"]) == cls:
		return {}
	var old := str(seg["class"])
	seg["class"] = cls
	seg["kind"] = kind_of(cls)
	var line := MapGeometry.polyline(seg, MapGeometry.node_index(map))
	return {
		"lines": [line],
		"erase": [{"line": line, "cls": old}],
		"add": [{"line": line, "cls": cls}],
	}


## Schnittpunkte der Linie [line] mit bestehenden Straßen (für Beschriftung, neue Kreuzungen).
static func crossings(map: MapData, line: PackedVector2Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var idx := MapGeometry.node_index(map)
	for seg: Dictionary in map.segments:
		if not KINDS.has(str(seg["kind"])):
			continue
		var other := MapGeometry.polyline(seg, idx)
		for i: int in line.size() - 1:
			for j: int in other.size() - 1:
				var hit: Variant = Geometry2D.segment_intersects_segment(
					line[i], line[i + 1], other[j], other[j + 1]
				)
				if hit != null and not _near_end(line, hit as Vector2):
					out.append(hit as Vector2)
	return out


static func _near_end(line: PackedVector2Array, p: Vector2) -> bool:
	return p.distance_to(line[0]) < 1.0 or p.distance_to(line[line.size() - 1]) < 1.0
