class_name RoadLift
extends RefCounted
## Height adjustment while building roads: Page Up/Page Down raises/lowers the end of
## the new street in fixed steps relative to the terrain. The start lies on the terrain;
## ends on an existing street (also the last end when chaining) take its height. The new
## street gets a profile between both ends (grade limit, rounding); it is invalid if the
## limit can't be kept. A street with an end off the terrain is stored with its profile
## (`profil_hand`); one lying on the terrain stays computed. Heights above and below the
## terrain are allowed (bridges and tunnels later).

const STEP := 1.0
const MIN_OFFSET := -12.0
const MAX_OFFSET := 24.0
## Distance in m within which an end takes the height of an existing street.
const SNAP_DIST := 2.0
## An end counts as raised/lowered from this deviation from the terrain, in m.
const HAND_TOL := 0.3

## Height of the free end above the terrain in m.
var offset := 0.0
var editor: RoadEditor


## Page Up/Page Down: true if [param code] changed the height.
func key(code: Key) -> bool:
	match code:
		KEY_PAGEUP:
			step(1)
		KEY_PAGEDOWN:
			step(-1)
		_:
			return false
	return true


## One step up (1) or down (-1); 0 changes nothing.
func step(direction: int) -> void:
	offset = clampf(offset + STEP * signi(direction), MIN_OFFSET, MAX_OFFSET)


## Line [param d] ({"line", "cls", "ys"?}) with heights: adds "line" (profile points),
## "ys" (relative to the terrain, for the preview), "abs" (Vector3), "hand", "grade",
## "limit" and "orig" (line as drawn).
func profile(d: Dictionary) -> Dictionary:
	var line: PackedVector2Array = d["line"]
	var cls := RoadRules.class_index(d["cls"])
	var out := d.duplicate()
	var pts: Array[Vector3] = []
	var rel: PackedFloat32Array = d.get("ys", PackedFloat32Array())
	for i: int in line.size():
		var y := _terrain(line[i]) + (rel[i] if i < rel.size() else 0.0)
		pts.append(Vector3(line[i].x, y, line[i].y))
	var limit := TerrainFollow.limit_of(editor.plan, cls)
	if rel.is_empty():
		pts[0].y = _end_height(line[0], 0.0)
		pts[pts.size() - 1].y = _end_height(line[line.size() - 1], offset)
		pts = _between(pts, limit, cls)
	out["orig"] = line
	out["abs"] = pts
	var xz := PackedVector2Array()
	var ends := PackedFloat32Array()
	for p: Vector3 in pts:
		xz.append(Vector2(p.x, p.z))
		ends.append(p.y - _terrain(Vector2(p.x, p.z)))
	out["line"] = xz
	out["ys"] = ends
	var lifted := absf(ends[0]) > HAND_TOL or absf(ends[ends.size() - 1]) > HAND_TOL
	out["hand"] = lifted or not rel.is_empty()
	out["grade"] = StreetGrades.max_grade(pts)
	out["limit"] = limit
	return out


## Profile between the fixed end heights of [param pts].
func _between(pts: Array[Vector3], limit: float, cls: int) -> Array[Vector3]:
	if TerrainFollow.native():
		var f := editor.follow
		return TerrainFollowNative.line(f.field if f.active else null, pts, limit, 0.0, 0.0, cls)
	var line := PackedVector2Array()
	for p: Vector3 in pts:
		line.append(Vector2(p.x, p.z))
	var total := maxf(SegmentProfile.length(line), 1e-6)
	var acc := 0.0
	var out: Array[Vector3] = pts.duplicate()
	for i: int in out.size():
		if i > 0:
			acc += line[i - 1].distance_to(line[i])
		out[i].y = lerpf(pts[0].y, pts[pts.size() - 1].y, acc / total)
	return out


## Street height at end [param p]: an existing street there, otherwise terrain + [param lift].
func _end_height(p: Vector2, lift: float) -> float:
	var best := SNAP_DIST
	var y := _terrain(p) + lift
	for r: StreetPlanData.Poly in editor.plan.roads:
		for i: int in r.points.size() - 1:
			var a := Vector2(r.points[i].x, r.points[i].z)
			var b := Vector2(r.points[i + 1].x, r.points[i + 1].z)
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			if q.distance_to(p) < best:
				best = q.distance_to(p)
				var t := a.distance_to(q) / maxf(a.distance_to(b), 1e-6)
				y = lerpf(r.points[i].y, r.points[i + 1].y, t)
	return y


## Natural terrain at [param p] (never below the water line).
func _terrain(p: Vector2) -> float:
	var f := editor.follow
	if f == null or not f.active:
		return 0.0
	return maxf(f.field.height_at(p.x, p.y), 0.0)


## Gives the new segment from [param res] (result of [method RoadEdit.add_polyline]) the
## profile of [param d] if it was raised or lowered by hand.
static func attach(map: MapData, res: Dictionary, d: Dictionary) -> void:
	if not bool(d.get("hand", false)) or not res.has("seg"):
		return
	var seg := RoadEdit.segment_by_id(map, int(res["seg"]))
	if seg.is_empty():
		return
	var poly := StreetPlanData.Poly.new()
	poly.points = d["abs"]
	poly.seg = map.segments.find(seg)
	var plan := StreetPlanData.new()
	plan.roads.append(poly)
	SegmentProfile.store(map, plan)
	seg[SegmentProfile.HAND] = true


## Inserts [param lines] (evaluated, with heights) into [param map] and removes the
## obstacles [param found]; merged result of [method RoadEdit.add_polyline].
static func build(map: MapData, lines: Array, found: Dictionary) -> Dictionary:
	var merged := {"lines": [], "spots": [], "add": []}
	for d: Dictionary in lines:
		var ys: PackedFloat32Array = (
			PackedFloat32Array() if d.has("orig") else d.get("ys", PackedFloat32Array())
		)
		var r := RoadEdit.add_polyline(map, d.get("orig", d["line"]), d["cls"], ys)
		attach(map, r, d)
		for k: String in merged:
			(merged[k] as Array).append_array(r.get(k, []))
	if (merged["lines"] as Array).is_empty():
		return {}
	RoadBlockers.remove_from_map(map, found)
	return merged
