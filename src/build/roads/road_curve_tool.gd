class_name RoadCurveTool
extends RefCounted
## Curve tool of the street editor: either start, corner point and end (the corner is rounded
## with the largest arc between two transition curves that fits both legs) or, from a street
## end or the end of the last curve, a tangent arc to the pointer. The geometry comes from
## [Alignment] (Rust); the result keeps its alignment as `trasse` in the map.

## Free space between the inner sidewalk edge and the arc center in m.
const INNER_SPACE := 2.0

## First point (xz), null before the first click.
var anchor: Variant = null
## Corner point (xz), null until placed.
var corner: Variant = null
## Heading the next curve has to keep at [member anchor] (rad), null = free.
var heading: Variant = null


func reset() -> void:
	anchor = null
	corner = null
	heading = null


## Click at [param snap] ([RoadSnap.snap]). Returns true when the curve is complete and should
## be committed; otherwise the click placed a point.
func press(map: MapData, snap: Dictionary) -> bool:
	var pos: Vector2 = snap["pos"]
	if anchor == null:
		anchor = pos
		corner = null
		heading = end_heading(map, int(snap.get("node", -1)))
		return false
	if corner == null and heading == null:
		corner = pos
		return false
	return true


## After a commit of [param d] ([method design]) the next curve continues tangentially.
func chain(d: Dictionary) -> void:
	var t: Dictionary = d["trasse"]
	var a: Vector2 = anchor
	var e := Alignment.end_pose(a, float(t["h"]), SegmentTrasse.elements(t))
	anchor = Vector2(e[0], e[1])
	heading = e[2]
	corner = null


## Curve for the pointer at [param pos] and class [param cls]:
## {"line", "cls", "trasse", "radius", "reason"}; a straight before the corner is set.
func design(pos: Vector2, cls: String) -> Dictionary:
	if anchor == null:
		return {}
	var a: Vector2 = anchor
	var h := 0.0
	var els := PackedFloat64Array()
	if heading != null:
		h = float(heading)
		els = Alignment.tangent_arc(a, h, pos)
	elif corner != null:
		var f := Alignment.fillet(a, corner as Vector2, pos, 0.0)
		if f.size() >= 6:
			h = f[0]
			els = f.slice(2)
	else:
		return {"line": PackedVector2Array([a, pos]), "cls": cls, "reason": ""}
	if els.is_empty():
		return {"line": PackedVector2Array([a, pos]), "cls": cls, "reason": "Kurve geht hier nicht"}
	var line := Alignment.sample(a, h, els, SegmentTrasse.STEP)
	line[line.size() - 1] = pos
	var r := Alignment.min_radius(els)
	var out := {"line": line, "cls": cls, "trasse": SegmentTrasse.value(h, els), "radius": r}
	out["reason"] = too_tight(r, cls)
	return out


## Dashed guides: both straights toward the corner, or the kept heading.
func guides(pos: Vector2) -> Array:
	if anchor == null:
		return []
	if corner != null:
		return [[anchor, corner], [corner, pos]]
	if heading != null:
		var a: Vector2 = anchor
		return [[a, a + Vector2.from_angle(float(heading)) * maxf(8.0, a.distance_to(pos) * 0.5)]]
	return []


## Smallest radius class [param cls] allows: the rule value, at least so wide that the inner
## sidewalk edge keeps [constant INNER_SPACE] from the arc center.
static func min_radius(cls: String) -> float:
	var c := RoadRules.class_index(cls)
	return maxf(StreetRules.min_curve_radius(c), StreetGraph.band_half(c) + INNER_SPACE)


## German reason when radius [param r] is below what [param cls] allows; "" if fine.
static func too_tight(r: float, cls: String) -> String:
	var need := min_radius(cls)
	if r >= need - 1e-3:
		return ""
	return "Kurve zu eng: Radius %d m, mindestens %d m" % [floori(r), ceili(need)]


## Heading leaving street end [param node] along its only street (rad); null unless the node
## exists and has exactly one street.
static func end_heading(map: MapData, node: int) -> Variant:
	if node < 0:
		return null
	var found: Array[Dictionary] = []
	for seg: Dictionary in map.segments:
		if (
			RoadEdit.KINDS.has(str(seg["kind"]))
			and (int(seg["a"]) == node or int(seg["b"]) == node)
		):
			found.append(seg)
	if found.size() != 1:
		return null
	var seg := found[0]
	var at_b := int(seg["b"]) == node
	var t: Variant = seg.get(SegmentTrasse.KEY)
	var els := SegmentTrasse.elements(t)
	if not els.is_empty() and Alignment.active():
		var start: Vector2 = RoadEdit.node_pos(map, int(seg["a"]))
		var h := float((t as Dictionary)["h"])
		return Alignment.end_pose(start, h, els)[2] if at_b else wrapf(h + PI, -PI, PI)
	var line := MapGeometry.polyline(seg, MapGeometry.node_index(map))
	var n := line.size()
	var d := line[n - 1] - line[n - 2] if at_b else line[0] - line[1]
	return d.angle() if d.length_squared() > 1e-9 else null


## Segment IDs of [param map] (before a change).
static func ids(map: MapData) -> Dictionary:
	var out := {}
	for seg: Dictionary in map.segments:
		out[int(seg["id"])] = true
	return out


## Gives the segment new since [param before] that runs along curve [param d] its alignment
## (only if its points are exactly the samples, so the stored heights still match).
static func keep_alignment(map: MapData, before: Dictionary, d: Dictionary) -> void:
	if not d.has("trasse"):
		return
	var line: PackedVector2Array = d["line"]
	for seg: Dictionary in map.segments:
		if before.has(int(seg["id"])) or (seg["points"] as Array).size() != line.size() - 2:
			continue
		var a: Variant = RoadEdit.node_pos(map, int(seg["a"]))
		if a != null and (a as Vector2).distance_to(line[0]) < 0.01:
			seg[SegmentTrasse.KEY] = (d["trasse"] as Dictionary).duplicate(true)
			return


## Adds the exact radius of [param designed] to evaluation [param ev]; its minimum radius is a
## hard limit.
static func add_info(ev: Dictionary, designed: Dictionary) -> void:
	var info: Dictionary = ev["info"]
	if designed.has("radius"):
		info["radius"] = designed["radius"]
	var why := str(designed.get("reason", ""))
	if not why.is_empty() and str(info["reason"]).is_empty():
		info["reason"] = why
		ev["valid"] = false
