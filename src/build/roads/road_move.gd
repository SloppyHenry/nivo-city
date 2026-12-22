class_name RoadMove
extends RefCounted
## Moving nodes ("Move" tool): click a junction or end, move, click.
## The connected streets follow (curves deform smoothly toward the fixed end);
## dropping on a node connects both, dropping on a street creates a T-junction.
## Pure, on map data. Tracks and bridge lines stay fixed.

## The length may drop to this fraction of the old radius if it was already too tight before.
const RADIUS_SLACK := 0.9


## Movable node at [p] (within [radius]); -1 if none.
static func pick(map: MapData, p: Vector2, radius: float) -> int:
	var fixed := {}
	var used := {}
	for s: Dictionary in map.segments:
		var into: Dictionary = used if RoadEdit.KINDS.has(str(s["kind"])) else fixed
		into[int(s["a"])] = true
		into[int(s["b"])] = true
	var best := -1
	var best_d := radius
	for n: Dictionary in map.nodes:
		var id := int(n["id"])
		if not used.has(id) or fixed.has(id):
			continue
		var d := Vector2(float(n["x"]), float(n["z"])).distance_to(p)
		if d <= best_d:
			best_d = d
			best = id
	return best


## Segmente am Knoten [id].
static func segments_at(map: MapData, id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: Dictionary in map.segments:
		if int(s["a"]) == id or int(s["b"]) == id:
			out.append(s)
	return out


## Target point for moved node [id]: {"pos", "node", "seg"} (another node, a foreign
## street or free). With [param level] only streets at the height of node [param id].
static func snap(
	map: MapData, id: int, p: Vector2, radius: float, level: RoadLevel = null
) -> Dictionary:
	var lift := level.lift_of(id) if level != null else 0.0
	var best := -1
	var best_d := radius
	for n: Dictionary in map.nodes:
		var d := Vector2(float(n["x"]), float(n["z"])).distance_to(p)
		if int(n["id"]) == id or d > best_d:
			continue
		if level == null or level.joins(int(n["id"]), lift):
			best_d = d
			best = int(n["id"])
	if best >= 0:
		return {"pos": RoadEdit.node_pos(map, best), "node": best, "seg": -1}
	var idx := MapGeometry.node_index(map)
	var out := {"pos": p, "node": -1, "seg": -1}
	var seg_d := radius * 0.8
	for s: Dictionary in map.segments:
		if int(s["a"]) == id or int(s["b"]) == id or not RoadEdit.KINDS.has(str(s["kind"])):
			continue
		var line := MapGeometry.polyline(s, idx)
		for j: int in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[j], line[j + 1])
			if q.distance_to(p) > seg_d:
				continue
			if level == null or not level.apart(s, q, lift):
				seg_d = q.distance_to(p)
				out = {"pos": q, "node": -1, "seg": int(s["id"])}
	return out


## Line [line] with its end (start if [at_start]) on [to]; inner points follow proportionally.
static func reshape(line: PackedVector2Array, at_start: bool, to: Vector2) -> PackedVector2Array:
	var total := RoadCurve.length(line)
	var delta := to - (line[0] if at_start else line[line.size() - 1])
	var out := PackedVector2Array()
	var s := 0.0
	for i: int in line.size():
		if i > 0:
			s += line[i - 1].distance_to(line[i])
		var t := s / total if total > 0.0 else 0.0
		out.append(line[i] + delta * (1.0 - t if at_start else t))
	return out


## Evaluates the move: {"valid", "lines" (new), "old", "info"}.
static func evaluate(map: MapData, id: int, to: Vector2) -> Dictionary:
	var info := {
		"length": 0.0,
		"radius": INF,
		"grade": 0.0,
		"crossings": 0,
		"blocked": 0,
		"bridge": false,
		"reason": ""
	}
	var idx := MapGeometry.node_index(map)
	var lines: Array = []
	var old: Array = []
	for s: Dictionary in segments_at(map, id):
		var line := MapGeometry.polyline(s, idx)
		var cls := str(s["class"])
		var moved := reshape(line, int(s["a"]) == id, to)
		old.append({"line": line, "cls": cls})
		var other := int(s["b"]) if int(s["a"]) == id else int(s["a"])
		if to.distance_to(idx[other]) <= RoadEdit.NODE_TOL:
			continue  # dropped when connecting
		_check(line, moved, cls, info)
		var br := RoadRules.with_bridge(moved, map.canal, cls)
		if br.has("error"):
			info["reason"] = br["error"]
		var entry := {"id": int(s["id"]), "line": moved, "cls": cls}
		if br.get("bridge", false):
			info["bridge"] = true
			entry["line"] = br["line"]
			entry["ys"] = br["ys"]
		lines.append(entry)
	var valid := str(info["reason"]).is_empty() and not old.is_empty()
	return {"valid": valid, "lines": lines, "old": old, "info": info}


static func _check(
	before: PackedVector2Array, after: PackedVector2Array, cls: String, info: Dictionary
) -> void:
	var was := RoadRules.check(before, cls)
	var now := RoadRules.check(after, cls)
	info["length"] = float(info["length"]) + float(now["length"])
	info["radius"] = minf(float(info["radius"]), float(now["radius"]))
	if now["ok"]:
		return
	var short := float(now["length"]) < minf(RoadRules.MIN_LENGTH, float(was["length"]))
	var tight := (
		float(now["radius"]) < StreetRules.min_curve_radius(RoadRules.class_index(cls))
		and float(now["radius"]) < float(was["radius"]) * RADIUS_SLACK
	)
	if short or tight:
		info["reason"] = now["reason"]


## Performs the move ([ev] from [method evaluate], [target] from [method snap]).
## Result like [method RoadEdit.add_polyline] for the partial rebuild; empty if there is nothing to do.
static func apply(map: MapData, id: int, target: Dictionary, ev: Dictionary) -> Dictionary:
	var to: Vector2 = target["pos"]
	var from: Vector2 = RoadEdit.node_pos(map, id)
	if from.distance_to(to) < 0.05:
		return {}
	var merge := int(target["node"])
	if int(target["seg"]) >= 0:
		merge = RoadEdit.split_at(map, int(target["seg"]), to)
	for d: Dictionary in ev["lines"]:
		_write_points(RoadEdit.segment_by_id(map, int(d["id"])), d)
	for n: Dictionary in map.nodes:
		if int(n["id"]) == id:
			n["x"] = snappedf(to.x, 0.0001)
			n["z"] = snappedf(to.y, 0.0001)
	if merge >= 0 and merge != id:
		_merge(map, id, merge)
	var lines: Array = []
	var spots: Array = [from, to]
	for d: Dictionary in ev["old"]:
		lines.append(d["line"])
		spots.append_array([d["line"][0], d["line"][d["line"].size() - 1]])
	for d: Dictionary in ev["lines"]:
		lines.append(d["line"])
		spots.append_array(RoadEdit.crossings(map, d["line"]))
	return {"lines": lines, "spots": spots, "add": ev["lines"], "erase": ev["old"]}


static func _write_points(seg: Dictionary, d: Dictionary) -> void:
	var line: PackedVector2Array = d["line"]
	var ys: PackedFloat32Array = d.get("ys", PackedFloat32Array())
	var before: Array = seg["points"]
	var pts: Array = []
	for i: int in range(1, line.size() - 1):
		var y := 0.0
		if ys.size() == line.size():
			y = ys[i]
		elif before.size() == line.size() - 2:
			y = float(before[i - 1][2])
		pts.append([snappedf(line[i].x, 0.0001), snappedf(line[i].y, 0.0001), snappedf(y, 0.001)])
	seg["points"] = pts
	seg.erase(SegmentTrasse.KEY)  # moved by hand: the line counts as drawn


## Attaches all segments of node [id] to node [into]; loops are dropped.
static func _merge(map: MapData, id: int, into: int) -> void:
	for s: Dictionary in segments_at(map, id):
		for end: String in ["a", "b"]:
			if int(s[end]) == id:
				s[end] = into
		if int(s["a"]) == int(s["b"]):
			map.segments.erase(s)
	RoadEdit._drop_orphans(map)
