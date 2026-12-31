class_name RoadRules
extends RefCounted
## Road building rules: types (classes of the map format), minimum length, minimum radius per type,
## line validation, bridge over the canal. Pure.

## Street types in the dock: [class name, label].
const TYPES: Array = [
	["GRID", "Gitter 8 m"],
	["COLLECTOR", "Sammler 9 m"],
	["BOULEVARD", "Boulevard 22 m"],
	["MAIN", "Haupt 16 m"],
	["LANE", "Gasse 4,5 m"],
	["PEDESTRIAN", "Fußgängerzone 8 m"],
	["HIGHWAY", "Autobahn 24 m"],
	["RAMP", "Auffahrt 8 m"],
	["FOOTPATH", "Fußweg 3 m"],
	["GRAVEL", "Schotterweg 3,5 m"],
	["FOREST", "Waldweg 2 m"],
]
## Shortest street in m.
const MIN_LENGTH := 8.0
## Bridge deck above the ground in m (must be above [constant BridgeMesher.MIN_CLEAR]).
const BRIDGE_HEIGHT := 3.0
## Point spacing on ramps in m.
const RAMP_STEP := 4.0


## Class index for the name.
static func class_index(cls_name: String) -> int:
	return int(StreetPlanData.CLASS_NAMES.get(cls_name, StreetGraph.Class.GRID))


## Validates line [line]: {"ok", "reason", "length", "radius"}.
static func check(line: PackedVector2Array, cls_name: String) -> Dictionary:
	var len := RoadCurve.length(line)
	var radius := RoadCurve.min_radius(line)
	var need := StreetRules.min_curve_radius(class_index(cls_name))
	var reason := ""
	if len < MIN_LENGTH:
		reason = "zu kurz (unter %d m)" % int(MIN_LENGTH)
	elif radius < need:
		reason = "Kurve zu eng (unter %d m Radius)" % int(need)
	return {"ok": reason.is_empty(), "reason": reason, "length": len, "radius": radius}


## Length parts of line [line] inside rectangle [rect]: distances (from the start) of entry and exit,
## each as [entry, exit]; empty if the line doesn't cross the rectangle.
static func spans_in(line: PackedVector2Array, rect: Rect2) -> Array:
	var out: Array = []
	var acc := 0.0
	var enter := -1.0
	var inside := false
	for i: int in line.size() - 1:
		var seg_len := line[i].distance_to(line[i + 1])
		var steps := maxi(8, ceili(seg_len / 2.0))
		for k: int in steps + 1:
			var t := float(k) / float(steps)
			var p := line[i].lerp(line[i + 1], t)
			var now := rect.has_point(p)
			if now and not inside:
				enter = acc + seg_len * t
			elif inside and not now:
				out.append([enter, acc + seg_len * t])
			inside = now
		acc += seg_len
	if inside:
		out.append([enter, acc])
	return out


## Bridge profile: line with heights over the canal band [canal] (x0, z0, x1, z1 of the map).
## Returns {"line", "ys", "bridge"}; without a crossing "bridge" is false and ys empty.
## Too short for the ramps: {"error": text}.
static func with_bridge(line: PackedVector2Array, canal: Array, cls_name: String) -> Dictionary:
	if canal.size() != 4:
		return {"line": line, "ys": PackedFloat32Array(), "bridge": false}
	var rect := Rect2(canal[0], canal[1], canal[2] - canal[0], canal[3] - canal[1]).grow(1.0)
	var spans := spans_in(line, rect)
	if spans.is_empty():
		return {"line": line, "ys": PackedFloat32Array(), "bridge": false}
	var limit: float = StreetGrades.MAX_GRADE[class_index(cls_name)]
	var ramp := BRIDGE_HEIGHT / (limit * 0.9)
	var total := RoadCurve.length(line)
	for s: Array in spans:
		if float(s[0]) < ramp + 2.0 or float(s[1]) > total - ramp - 2.0:
			return {"error": "zu kurz für Brücke (Rampen %d m)" % int(ramp)}
	return _profile(line, spans, ramp)


static func _profile(line: PackedVector2Array, spans: Array, ramp: float) -> Dictionary:
	var total := RoadCurve.length(line)
	var cuts := {}
	var s := 0.0
	while s < total:
		cuts[snappedf(s, 0.01)] = true
		s += RAMP_STEP
	cuts[snappedf(total, 0.01)] = true
	for sp: Array in spans:
		cuts[snappedf(float(sp[0]), 0.01)] = true
		cuts[snappedf(float(sp[1]), 0.01)] = true
	var keys := cuts.keys()
	keys.sort()
	var pts := PackedVector2Array()
	var ys := PackedFloat32Array()
	for k: float in keys:
		pts.append(_point_at(line, k))
		ys.append(_height(k, spans, ramp))
	return {"line": pts, "ys": ys, "bridge": true}


static func _height(s: float, spans: Array, ramp: float) -> float:
	var best := 0.0
	for sp: Array in spans:
		var d := maxf(0.0, maxf(float(sp[0]) - s, s - float(sp[1])))
		best = maxf(best, clampf(1.0 - d / ramp, 0.0, 1.0))
	return best * BRIDGE_HEIGHT


static func _point_at(line: PackedVector2Array, s: float) -> Vector2:
	var acc := 0.0
	for i: int in line.size() - 1:
		var l := line[i].distance_to(line[i + 1])
		if acc + l >= s and l > 1e-9:
			return line[i].lerp(line[i + 1], (s - acc) / l)
		acc += l
	return line[line.size() - 1]
