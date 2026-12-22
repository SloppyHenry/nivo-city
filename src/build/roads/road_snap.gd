class_name RoadSnap
extends RefCounted
## Snapping while building roads (modeled on city builders), in this order:
## node, street (splitting the edge), guide lines (extension and perpendicular of the streets at
## their ends), with Shift 15° angles, otherwise lengths in 8 m steps. Pure, on map data.

## Length of one step in m.
const LENGTH_STEP := 8.0
## Angle step with Shift in degrees.
const ANGLE_STEP := 15.0
## Guide lines only for nodes this close to the pointer, in m.
const GUIDE_RANGE := 160.0


## Snap radius in m for camera height [height].
static func radius_for(height: float) -> float:
	return clampf(height * 0.025, 2.5, 12.0)


## Guide line index: per node {"pos", "dirs"} with the directions of its streets
## (pointing away from the node). Rebuild when the network changes.
static func build_index(map: MapData) -> Array:
	var idx := MapGeometry.node_index(map)
	var dirs := {}
	for seg: Dictionary in map.segments:
		if not RoadEdit.KINDS.has(str(seg["kind"])):
			continue
		var line := MapGeometry.polyline(seg, idx)
		if line.size() < 2:
			continue
		_add_dir(dirs, int(seg["a"]), (line[1] - line[0]).normalized())
		var n := line.size()
		_add_dir(dirs, int(seg["b"]), (line[n - 2] - line[n - 1]).normalized())
	var out: Array = []
	for id: int in dirs:
		out.append({"pos": idx[id], "dirs": dirs[id]})
	return out


static func _add_dir(dirs: Dictionary, id: int, d: Vector2) -> void:
	if not dirs.has(id):
		dirs[id] = []
	(dirs[id] as Array).append(d)


## Snapped point for pointer [raw]: {"pos", "kind", "node", "seg"}.
## [kind]: node, street, guide, angle, length or free. [anchor]: last point (null = none).
## With [param lift] only streets on the level being built at ([RoadLevel]).
static func snap(
	map: MapData,
	index: Array,
	raw: Vector2,
	anchor: Variant,
	shift: bool,
	radius: float,
	lift: RoadLift = null
) -> Dictionary:
	var lv: RoadLevel = lift.level if lift != null else null
	var h := lift.offset if lift != null else 0.0
	var node := RoadEdit.node_at(map, raw, radius) if lv == null else lv.node_at(raw, radius, h)
	if node >= 0:
		return {"pos": RoadEdit.node_pos(map, node), "kind": "node", "node": node, "seg": -1}
	var r := radius * 0.8
	var hit := RoadEdit.nearest_segment(map, raw, r) if lv == null else lv.segment_at(raw, r, h)
	if not hit.is_empty():
		var seg: Dictionary = hit["seg"]
		return {"pos": hit["pos"], "kind": "street", "node": -1, "seg": int(seg["id"])}
	var g: Dictionary = _guide(index, raw, radius * 0.7)
	if not g.is_empty():
		return {"pos": g["pos"], "guide_from": g["from"], "kind": "guide", "node": -1, "seg": -1}
	if anchor != null:
		return _from_anchor(anchor as Vector2, raw, shift)
	return {"pos": raw, "kind": "free", "node": -1, "seg": -1}


## Nearest point on a guide line (extension/perpendicular) within [tol]; {} without a hit.
static func _guide(index: Array, raw: Vector2, tol: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := tol
	for e: Dictionary in index:
		var pos: Vector2 = e["pos"]
		if pos.distance_to(raw) > GUIDE_RANGE:
			continue
		for d: Vector2 in e["dirs"]:
			for dir: Vector2 in [-d, d.orthogonal()]:
				var along := (raw - pos).dot(dir)
				if along < 4.0:
					continue
				var q := pos + dir * along
				var dist := q.distance_to(raw)
				if dist < best_d:
					best_d = dist
					best = {"pos": q, "from": pos}
	return best


static func _from_anchor(anchor: Vector2, raw: Vector2, shift: bool) -> Dictionary:
	var v := raw - anchor
	var len := v.length()
	if len < 0.5:
		return {"pos": raw, "kind": "free", "node": -1, "seg": -1}
	var ang := v.angle()
	if shift:
		ang = snappedf(ang, deg_to_rad(ANGLE_STEP))
	len = maxf(LENGTH_STEP, snappedf(len, LENGTH_STEP))
	var kind := "angle" if shift else "length"
	return {"pos": anchor + Vector2.from_angle(ang) * len, "kind": kind, "node": -1, "seg": -1}
