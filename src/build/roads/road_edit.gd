class_name RoadEdit
extends RefCounted
## Editing the street network in the map data ([MapData]): create nodes and segments,
## split at a point, demolish, change type. Pure data, no nodes.
## Junctions appear by themselves when the network is built; a split only happens
## where a new end lies on an existing street (snapping).

## Closer than this (m), a point counts as the same node.
const NODE_TOL := 0.75
## Street kinds that road building edits.
const KINDS: Array[String] = ["strasse", "parkweg"]
const CUT := &"StreetCutNative"


## Segment kind (`kind`) for the class: paths are "parkweg", everything else "strasse".
static func kind_of(cls: String) -> String:
	return "parkweg" if MapPlan.PARK_CLASSES.has(cls) else "strasse"


## Node position (xz) for [id]; null without a node.
static func node_pos(map: MapData, id: int) -> Variant:
	for n: Dictionary in map.nodes:
		if int(n["id"]) == id:
			return Vector2(float(n["x"]), float(n["z"]))
	return null


## ID of the node at [p] (within [tol]); -1 if none. [param skip]: node ids to ignore.
static func node_at(map: MapData, p: Vector2, tol: float = NODE_TOL, skip := {}) -> int:
	var best := -1
	var best_d := tol
	for n: Dictionary in map.nodes:
		var d := Vector2(float(n["x"]), float(n["z"])).distance_to(p)
		if d <= best_d and not skip.has(int(n["id"])):
			best_d = d
			best = int(n["id"])
	return best


static func _next_id(list: Array[Dictionary]) -> int:
	var m := -1
	for d: Dictionary in list:
		m = maxi(m, int(d["id"]))
	return m + 1


## New node at [p] (or the existing one there, unless [param fresh]); returns the ID.
static func add_node(map: MapData, p: Vector2, fresh := false) -> int:
	var have := -1 if fresh else node_at(map, p)
	if have >= 0:
		return have
	var id := _next_id(map.nodes)
	map.nodes.append({"id": id, "x": snappedf(p.x, 0.0001), "z": snappedf(p.y, 0.0001), "y": 0.0})
	return id


static func node_by_id(map: MapData, id: int) -> Dictionary:
	for n: Dictionary in map.nodes:
		if int(n["id"]) == id:
			return n
	return {}


static func segment_by_id(map: MapData, id: int) -> Dictionary:
	for s: Dictionary in map.segments:
		if int(s["id"]) == id:
			return s
	return {}


## Splits segment [seg_id] at [p] (foot point on its line) and returns the ID of the
## node there. If [p] is at an end, it is that node; otherwise two segments result
## (`native/rust/src/street_cut`, shared with the map server).
## [param fresh]: a node lying there belongs to another level and is not reused.
static func split_at(map: MapData, seg_id: int, p: Vector2, fresh := false) -> int:
	var seg := segment_by_id(map, seg_id)
	if seg.is_empty():
		return -1
	var line := MapGeometry.polyline(seg, MapGeometry.node_index(map))
	var prof := SegmentProfile.flat(seg)
	var cut: Dictionary = ClassDB.class_call_static(CUT, &"cut", line, prof, p, NODE_TOL)
	if cut.has("end"):
		return int(seg["a"] if int(cut["end"]) == 0 else seg["b"])
	var n := add_node(map, cut["pos"], fresh)
	var inner: Array = seg["points"]
	var first := seg.duplicate(true)
	var second := seg.duplicate(true)
	first["b"] = n
	first["points"] = inner.slice(0, int(cut["first"]))
	second["id"] = _next_id(map.segments)
	second["a"] = n
	second["points"] = inner.slice(int(cut["second"]), inner.size())
	SegmentProfile.set_halves([first, second], cut.get("profiles", []), node_by_id(map, n))
	first.erase(SegmentTrasse.KEY)  # the parts keep their sampled points as polylines
	second.erase(SegmentTrasse.KEY)
	map.segments[map.segments.find(seg)] = first
	map.segments.append(second)
	return n


## Foot point of [p] on line [line]: [point, index of the piece].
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


## Creates a segment from node [a] to [b] with inner points [inner] (xz); ID.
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


## Inserts a polyline [line] (xz, ends snapped) as a segment: ends on
## nodes or on streets (which are split there). Returns {"seg": ID, "lines": [lines]}
## with all changed lines (for the partial rebuild); empty if too short. With [param level]
## the ends only join streets at the heights [param lifts] (start, end) above the terrain.
static func add_polyline(
	map: MapData,
	line: PackedVector2Array,
	cls: String,
	ys: PackedFloat32Array = PackedFloat32Array(),
	level: RoadLevel = null,
	lifts: Array = [0.0, 0.0]
) -> Dictionary:
	if line.size() < 2:
		return {}
	var lines: Array = [line]
	var ends: Array[int] = []
	ends.append(_end_node(map, line[0], lines, level, float(lifts[0])))
	ends.append(_end_node(map, line[line.size() - 1], lines, level, float(lifts[1])))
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


## Node for a line end: existing node, split of a street or a new node.
static func _end_node(map: MapData, p: Vector2, lines: Array, level: RoadLevel, lift: float) -> int:
	var have := node_at(map, p) if level == null else level.node_at(p, NODE_TOL, lift)
	if have >= 0:
		return have
	var near := NODE_TOL * 2.0
	var hit := nearest_segment(map, p, near) if level == null else level.segment_at(p, near, lift)
	if hit.is_empty():
		return add_node(map, p, level != null)
	var idx := MapGeometry.node_index(map)
	lines.append(MapGeometry.polyline(hit["seg"], idx))
	return split_at(map, int(hit["seg"]["id"]), p, level != null)


## Nearest street segment (kind strasse/parkweg) to [p] within [max_d]:
## {"seg": segment, "pos": foot point, "dist": distance}; empty without a hit.
## [param skip]: segment ids to ignore.
static func nearest_segment(map: MapData, p: Vector2, max_d: float, skip := {}) -> Dictionary:
	var idx := MapGeometry.node_index(map)
	var best := {}
	var best_d := max_d
	for seg: Dictionary in map.segments:
		if not KINDS.has(str(seg["kind"])) or skip.has(int(seg["id"])):
			continue
		var line := MapGeometry.polyline(seg, idx)
		for j: int in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[j], line[j + 1])
			var d := q.distance_to(p)
			if d <= best_d:
				best_d = d
				best = {"seg": seg, "pos": q, "dist": d}
	return best


## Demolishes segment [seg_id]; nodes without a segment disappear. Returns its line.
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


## Changes the class of segment [seg_id] (e.g. "MAIN"); returns the line as changed.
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


## Sets German and English names on segment [seg_id]; empty dict if unchanged.
static func set_names(map: MapData, seg_id: int, name_de: String, name_en: String) -> Dictionary:
	var seg := segment_by_id(map, seg_id)
	if seg.is_empty():
		return {}
	var de := name_de.strip_edges().left(200)
	var en := name_en.strip_edges().left(200)
	if str(seg.get("name", "")) == de and str(seg.get("name_en", "")) == en:
		return {}
	seg["name"] = de
	if en.is_empty():
		seg.erase("name_en")
	else:
		seg["name_en"] = en
	return {"lines": []}


## Intersections of line [line] with existing streets (for the label, new junctions).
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
