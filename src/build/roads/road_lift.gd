class_name RoadLift
extends RefCounted
## Height adjustment while building roads, one height for all: Page Up/Page Down raises or
## lowers the next point of the new street in fixed steps relative to the terrain. A point
## keeps the height it had when it was clicked ([method fix_start]), so a ramp is two clicks
## at two heights. Ends on an existing street of that level ([RoadLevel]; also the last end
## when chaining) take its height. The new street gets a profile between both ends (grade limit, rounding); it
## is invalid if the limit can't be kept (the ramp is too short). Crossings
## ([RoadCrossings]) pass over or under from 5 m height gap, otherwise an automatic street
## meets the other one at its height. The construction kind ([StreetKind]) follows from the
## profile or is forced ([member forced]). A street off the terrain, forced or crossing
## others is stored with its profile (`profil`; `profil_hand` if raised or lowered).

const STEP := 2.0
const MIN_OFFSET := -16.0
const MAX_OFFSET := 24.0
## An end counts as raised/lowered from this deviation from the terrain, in m.
const HAND_TOL := 0.3
## An end this far off the terrain (just under one step) makes the whole piece run evenly
## between its ends; smaller deviations (cuts, embankments of streets there) follow it.
const EVEN_FROM := 1.9

## Height of the next point above the terrain in m (the one height the player sets).
var offset := 0.0
## Height the start point had when it was clicked ([method fix_start]), in m.
var start_offset := 0.0
## Construction kind the new street is built as (0 automatic, [constant StreetKind.BRIDGE],
## [constant StreetKind.TUNNEL]).
var forced := 0
var editor: RoadEditor:
	set(v):
		editor = v
		level.editor = v
## Which streets the ends join.
var level := RoadLevel.new()

## Search index over the streets of [member _index_plan] (rebuilt with every new plan).
var _index: GraphHeights
var _index_plan: StreetPlanData
## Height the clicked point gets ([method aim]); NAN before a click.
var _aimed := NAN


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


## One step up (1) or down (-1) of the next point; 0 changes nothing.
func step(direction: int) -> void:
	offset = clampf(offset + STEP * signi(direction), MIN_OFFSET, MAX_OFFSET)


## Before the click at [param p] changes the map: remembers the height the point gets there.
func aim(p: Vector2) -> void:
	_aimed = level.lift_at(p, offset)


## A point was clicked: it keeps its height as the start of the next street.
func fix_start() -> void:
	start_offset = offset if is_nan(_aimed) else _aimed
	_aimed = NAN


## Back to ground level (new map, tool reset).
func reset() -> void:
	offset = 0.0
	start_offset = 0.0


## true while the street being built ([param current], an evaluation of [RoadCandidates])
## or the next point lies below the terrain: the underground view then shows it.
func goes_below(current: Dictionary, drawing: bool) -> bool:
	if offset < -HAND_TOL:
		return true
	if not drawing or current.is_empty():
		return false
	var info: Dictionary = current["info"]
	return (
		float(info.get("len_%d" % StreetKind.TUNNEL, 0.0)) >= 1.0
		or float(info.get("start_height", 0.0)) < -HAND_TOL
		or float(info.get("end_height", 0.0)) < -HAND_TOL
	)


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
	var a := Vector2(pts[0].x, pts[0].z)
	var b := Vector2(pts[n].x, pts[n].z)
	pts[0].y = _end_height(a, start_offset)
	pts[n].y = _end_height(b, offset)
	out["lifts"] = [start_offset, offset]
	if editor.map != null:
		var reach := GraphHeights.MAX_DIST
		out["apart"] = level.passes(a, reach, start_offset) or level.passes(b, reach, offset)
	var even := forced != 0 or _off(pts[0]) or _off(pts[n])
	var free := _between(pts, limit, cls, even)
	var c := RoadCrossings.resolve(
		editor.plan,
		free,
		forced,
		func(p: Array[Vector3]) -> Array[Vector3]: return _between(p, limit, cls, even)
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
	var crossing := int(out["over"]) + int(out["pins"]) > 0 or bool(out.get("apart", false))
	out["store"] = lifted or forced != 0 or crossing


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


## true if end [param p] was raised or lowered (or joins a street up or down there).
func _off(p: Vector3) -> bool:
	return absf(p.y - _terrain(Vector2(p.x, p.z))) >= EVEN_FROM


## Profile between the fixed end heights of [param pts]: along the terrain, or
## [param even] from one height to the other (raised, lowered, forced kind).
func _between(pts: Array[Vector3], limit: float, cls: int, even: bool) -> Array[Vector3]:
	if TerrainFollow.native():
		if even:
			return TerrainFollowNative.straight(pts, limit, cls)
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


## Street height at end [param p]: a street it joins there, otherwise terrain + [param lift].
func _end_height(p: Vector2, lift: float) -> float:
	if _index_plan != editor.plan:
		_index_plan = editor.plan
		_index = GraphHeights.index_of(editor.plan)
	return level.end_height(p, lift, _index)


## Natural terrain at [param p] (never below the water line).
func _terrain(p: Vector2) -> float:
	return level.terrain(p)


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
## With [param level] the ends join only streets at their height.
static func build(
	map: MapData, lines: Array, found: Dictionary, level: RoadLevel = null
) -> Dictionary:
	var merged := {"lines": [], "spots": [], "add": []}
	for d: Dictionary in lines:
		var ys: PackedFloat32Array = (
			PackedFloat32Array() if d.has("orig") else d.get("ys", PackedFloat32Array())
		)
		var lifts: Array = d.get("lifts", [0.0, 0.0])
		var r := RoadEdit.add_polyline(map, d.get("orig", d["line"]), d["cls"], ys, level, lifts)
		attach(map, r, d)
		for k: String in merged:
			(merged[k] as Array).append_array(r.get(k, []))
	if (merged["lines"] as Array).is_empty():
		return {}
	RoadBlockers.remove_from_map(map, found)
	return merged
