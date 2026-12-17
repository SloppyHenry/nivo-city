class_name RoadCandidates
extends RefCounted
## Road building candidates: lines for grid and curve, validation (rules, bridge, new
## junctions, things that make way) and measurements for the label. Pure, on map data.

const MAX_GRID_LINES := 40


## Lines of a grid in rectangle [a]–[b] with spacing [spacing] (edge included).
static func grid_lines(a: Vector2, b: Vector2, spacing: float, cls: String) -> Array:
	var lo := a.min(b)
	var hi := a.max(b)
	var out: Array = []
	if hi.x - lo.x < RoadRules.MIN_LENGTH or hi.y - lo.y < RoadRules.MIN_LENGTH:
		return out
	for x: float in _steps(lo.x, hi.x, spacing):
		out.append({"line": PackedVector2Array([Vector2(x, lo.y), Vector2(x, hi.y)]), "cls": cls})
	for z: float in _steps(lo.y, hi.y, spacing):
		out.append({"line": PackedVector2Array([Vector2(lo.x, z), Vector2(hi.x, z)]), "cls": cls})
	return out


static func _steps(lo: float, hi: float, spacing: float) -> Array[float]:
	var out: Array[float] = []
	var s := maxf(spacing, 16.0)
	var n := maxi(1, roundi((hi - lo) / s))
	for i: int in n + 1:
		out.append(lerpf(lo, hi, float(i) / float(n)))
	return out


## Checks [lines] ({"line","cls"}) against rules and map. Result:
## {"valid", "lines" (with heights), "info", "found" (obstacles)}. With [param lift] the
## lines get a profile ([RoadLift]); a violated grade limit makes them invalid.
static func evaluate(
	map: MapData, lines: Array, houses: Array, kit: Array, skip: Dictionary, lift: RoadLift = null
) -> Dictionary:
	var info := {
		"length": 0.0,
		"radius": INF,
		"grade": 0.0,
		"crossings": 0,
		"blocked": 0,
		"bridge": false,
		"reason": ""
	}
	var out: Array = []
	if lines.size() > MAX_GRID_LINES:
		info["reason"] = "zu viele Linien (über %d)" % MAX_GRID_LINES
	for d: Dictionary in lines:
		var one := _one(map, d, info)
		out.append(_lifted(lift, one, info) if lift != null else one)
	var found := RoadBlockers.find(map, houses, kit, skip, RoadBlockers.zones(out))
	info["blocked"] = RoadBlockers.count(found)
	return {"valid": str(info["reason"]).is_empty(), "lines": out, "info": info, "found": found}


static func _one(map: MapData, d: Dictionary, info: Dictionary) -> Dictionary:
	var line: PackedVector2Array = d["line"]
	var chk := RoadRules.check(line, d["cls"])
	info["length"] = float(info["length"]) + float(chk["length"])
	info["radius"] = minf(float(info["radius"]), float(chk["radius"]))
	if not chk["ok"] and str(info["reason"]).is_empty():
		info["reason"] = chk["reason"]
	info["crossings"] = int(info["crossings"]) + RoadEdit.crossings(map, line).size()
	var br := RoadRules.with_bridge(line, map.canal, d["cls"])
	if br.has("error"):
		if str(info["reason"]).is_empty():
			info["reason"] = br["error"]
		return d
	if br["bridge"]:
		info["bridge"] = true
		info["grade"] = maxf(float(info["grade"]), _max_grade(br["line"], br["ys"]))
		return {"line": br["line"], "cls": d["cls"], "ys": br["ys"]}
	return d


static func _lifted(lift: RoadLift, d: Dictionary, info: Dictionary) -> Dictionary:
	var out := lift.profile(d)
	var ys: PackedFloat32Array = out["ys"]
	info["lift"] = lift.offset
	info["end_height"] = ys[ys.size() - 1]
	info["grade"] = maxf(float(info["grade"]), float(out["grade"]))
	if float(out["grade"]) > float(out["limit"]) + 1e-3 and str(info["reason"]).is_empty():
		info["reason"] = "zu steil (über %d %%)" % roundi(float(out["limit"]) * 100.0)
	return out


static func _max_grade(line: PackedVector2Array, ys: PackedFloat32Array) -> float:
	var g := 0.0
	for i: int in line.size() - 1:
		var run := line[i].distance_to(line[i + 1])
		if run > 0.01:
			g = maxf(g, absf(ys[i + 1] - ys[i]) / run)
	return g
