class_name RoadLift
extends RefCounted
## Height adjustment while building roads: Page Up/Page Down raises/lowers the end of
## the new street in fixed steps relative to the terrain, with Shift the start (a bridge
## from ramp to ramp). Ends on an existing street (also the last end when chaining) take
## its height. The new street gets a profile between both ends (grade limit, rounding); it
## is invalid if the limit can't be kept (the ramp is too short). Crossings
## ([RoadCrossings]) pass over or under from 5 m height gap, otherwise an automatic street
## meets the other one at its height. The construction kind ([StreetKind]) follows from the
## profile or is forced ([member forced]). A street off the terrain, forced or crossing
## others is stored with its profile (`profil`; `profil_hand` if raised or lowered).

const STEP := 1.0
const MIN_OFFSET := -12.0
const MAX_OFFSET := 24.0
## An end counts as raised/lowered from this deviation from the terrain, in m.
const HAND_TOL := 0.3

## Height of the free end and of the start above the terrain in m.
var offset := 0.0
var start_offset := 0.0
## Construction kind the new street is built as (0 automatic, [constant StreetKind.BRIDGE],
## [constant StreetKind.TUNNEL]).
var forced := 0
var editor: RoadEditor

## Search index over the streets of [member _index_plan] (rebuilt with every new plan).
var _index: GraphHeights
var _index_plan: StreetPlanData


## Page Up/Page Down (with [param shift] the start): true if [param code] changed a height.
func key(code: Key, shift := false) -> bool:
	match code:
		KEY_PAGEUP:
			step(1, shift)
		KEY_PAGEDOWN:
			step(-1, shift)
		_:
			return false
	return true


## One step up (1) or down (-1) of the end (or of the start); 0 changes nothing.
func step(direction: int, at_start := false) -> void:
	var v := clampf(
		(start_offset if at_start else offset) + STEP * signi(direction), MIN_OFFSET, MAX_OFFSET
	)
	if at_start:
		start_offset = v
	else:
		offset = v


## Line [param d] ({"line", "cls", "ys"?}) with heights: adds "line" (profile points),
## "ys" (relative to the terrain, for the preview), "abs" (Vector3), "hand", "store",
## "forced", "grade", "limit", "orig" (line as drawn), "kinds" (stretches), "over" and
## "pins" (crossings without/with junction), "reason" and "ramp" ([needed, available]).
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
	out["over"] = 0
	out["pins"] = 0
	if rel.is_empty():
		pts = _with_crossings(out, pts, limit, cls)
	out["orig"] = line
	out["abs"] = pts
	_measure(out, pts)
	_water_reason(out, pts, limit)
	if not rel.is_empty():
		out["hand"] = true
		out["store"] = true
	out["grade"] = StreetGrades.max_grade(pts)
	out["limit"] = limit
	return out


## Ends at their heights, profile between them and through the crossings.
func _with_crossings(
	out: Dictionary, pts: Array[Vector3], limit: float, cls: int
) -> Array[Vector3]:
	var n := pts.size() - 1
	pts[0].y = _end_height(Vector2(pts[0].x, pts[0].z), start_offset)
	pts[n].y = _end_height(Vector2(pts[n].x, pts[n].z), offset)
	var free := _between(pts, limit, cls)
	var c := RoadCrossings.resolve(
		editor.plan,
		free,
		forced,
		func(p: Array[Vector3]) -> Array[Vector3]: return _between(p, limit, cls)
	)
	out["over"] = c["over"]
	out["pins"] = c["pins"]
	out["reason"] = c["reason"]
	out["ramp"] = RoadCrossings.ramp(c["fixed"], limit)
	return c["pts"]


## Relative heights, kinds and the storage flags of [param out] for the points [param pts].
func _measure(out: Dictionary, pts: Array[Vector3]) -> void:
	var xz := PackedVector2Array()
	var ends := PackedFloat32Array()
	for p: Vector3 in pts:
		xz.append(Vector2(p.x, p.z))
		ends.append(p.y - _terrain(Vector2(p.x, p.z)))
	out["line"] = xz
	out["ys"] = ends
	var lifted := absf(ends[0]) > HAND_TOL or absf(ends[ends.size() - 1]) > HAND_TOL
	out["hand"] = lifted
	out["forced"] = forced
	out["kinds"] = _kinds(pts)
	out["store"] = bool(out["hand"]) or forced != 0 or int(out["over"]) + int(out["pins"]) > 0


## A street that stays below the clearance over water (too short for the ramps) is
## invalid with a reason; a tunnel under the water is fine.
func _water_reason(out: Dictionary, pts: Array[Vector3], limit: float) -> void:
	if not str(out.get("reason", "")).is_empty() or not StreetKind.native():
		return
	var f := editor.follow
	if f == null or not f.active:
		return
	var g := TerrainFollowNative.grid(f.field)
	var gap: PackedFloat32Array = ClassDB.class_call_static(
		StreetKind.NATIVE,
		&"water_gap",
		g[0],
		g[1],
		g[2],
		g[3],
		StreetKind.water(f.field),
		PackedVector3Array(pts)
	)
	if gap.is_empty() or StreetKind.at(out["kinds"], gap[0]) == StreetKind.TUNNEL:
		return
	out["reason"] = (
		"zu kurz für Brücke über Wasser: %.1f m zu tief (Rampen brauchen %d m)"
		% [gap[1], ceili(gap[1] / maxf(limit * 0.97, 1e-3))]
	)


## Stretches of the new street ([StreetKind]).
func _kinds(pts: Array[Vector3]) -> PackedFloat32Array:
	if not StreetKind.native():
		return PackedFloat32Array()
	var f := editor.follow
	var field: HeightField = f.field if f != null and f.active else null
	var g := TerrainFollowNative.grid(field)
	var res: Array = ClassDB.class_call_static(
		StreetKind.NATIVE,
		&"kinds",
		g[0],
		g[1],
		g[2],
		g[3],
		StreetKind.water(field),
		[PackedVector3Array(pts)] as Array[PackedVector3Array],
		PackedByteArray([forced])
	)
	return res[0]


## Profile between the fixed end heights of [param pts].
## A forced bridge or tunnel runs straight between its ends (it doesn't follow the terrain).
func _between(pts: Array[Vector3], limit: float, cls: int) -> Array[Vector3]:
	if TerrainFollow.native() and forced == 0:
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
	if _index_plan != editor.plan:
		_index_plan = editor.plan
		_index = GraphHeights.index_of(editor.plan)
	return _index.height_near(p, _terrain(p) + lift)


## Natural terrain at [param p] (never below the water line).
func _terrain(p: Vector2) -> float:
	var f := editor.follow
	if f == null or not f.active:
		return 0.0
	return maxf(f.field.height_at(p.x, p.y), 0.0)


## Gives the new segment from [param res] (result of [method RoadEdit.add_polyline]) the
## profile of [param d] if it has to be kept (raised, lowered, forced kind, crossings) and
## its forced kind.
static func attach(map: MapData, res: Dictionary, d: Dictionary) -> void:
	if not res.has("seg"):
		return
	var seg := RoadEdit.segment_by_id(map, int(res["seg"]))
	if seg.is_empty():
		return
	StreetKind.set_forced(seg, int(d.get("forced", 0)))
	if not bool(d.get("store", d.get("hand", false))):
		return
	var poly := StreetPlanData.Poly.new()
	poly.points = d["abs"]
	poly.seg = map.segments.find(seg)
	var plan := StreetPlanData.new()
	plan.roads.append(poly)
	SegmentProfile.store(map, plan)
	if bool(d.get("hand", false)):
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
