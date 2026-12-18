class_name RoadCrossings
extends RefCounted
## Crossings of a new street with the existing ones while building ([RoadLift]): with at
## least [constant StreetKind.MIN_GAP] m height gap (or built as bridge/tunnel) it passes
## over or under without a junction; closer than that an automatic street meets the other
## one at its height (junction), a bridge or tunnel there is invalid with a reason.


## [param pts] against the streets of [param plan]. [param between] (Array[Vector3] ->
## Array[Vector3]) profiles a piece between its end heights. Result: {"pts", "over"
## (grade-separated crossings), "pins" (junctions), "reason" (empty = fine), "fixed"
## (stations and heights that are given: ends and junctions)}.
static func resolve(
	plan: StreetPlanData, pts: Array[Vector3], forced: int, between: Callable
) -> Dictionary:
	var out := {"pts": pts, "over": 0, "pins": 0, "reason": ""}
	var total := StreetKindCut.length(pts)
	var fixed: Array = [[0.0, pts[0].y]]
	for c: Array in _crossings(plan, pts):
		var gap := float(c[3]) - float(c[4])
		if absf(gap) >= StreetKind.MIN_GAP:
			out["over"] = int(out["over"]) + 1
		elif forced != 0:
			out["reason"] = (
				"Höhenabstand %.1f m zur Straße (mind. %d m)" % [absf(gap), int(StreetKind.MIN_GAP)]
			)
		elif _deep(plan, c):
			out["reason"] = (
				"Kreuzung mit Brücke/Tunnel: mind. %d m Höhenabstand" % int(StreetKind.MIN_GAP)
			)
		else:
			fixed.append([float(c[0]), float(c[4])])
	fixed.append([total, pts[pts.size() - 1].y])
	out["fixed"] = fixed
	out["pins"] = fixed.size() - 2
	if int(out["pins"]) > 0:
		out["pts"] = _pinned(pts, fixed, between)
	return out


## Crossings as [station, x, z, new height, other height] ([code]StreetKindNative[/code]).
static func _crossings(plan: StreetPlanData, pts: Array[Vector3]) -> Array:
	var out: Array = []
	if plan == null or not StreetKind.native():
		return out
	var others: Array[PackedVector3Array] = []
	for r: StreetPlanData.Poly in plan.roads:
		if StreetGraph.GRAPH_CLASSES.has(r.cls):
			others.append(PackedVector3Array(r.points))
	var raw: PackedFloat32Array = ClassDB.class_call_static(
		StreetKind.NATIVE, &"crossings", PackedVector3Array(pts), others
	)
	for i: int in range(0, raw.size(), 6):
		out.append([raw[i], raw[i + 1], raw[i + 2], raw[i + 3], raw[i + 4]])
	return out


## true if the other street is a bridge or tunnel at crossing [param c].
static func _deep(plan: StreetPlanData, c: Array) -> bool:
	if plan.kind_index == null:
		return false
	var k := plan.kind_index.kind_at(Vector3(float(c[1]), float(c[4]), float(c[2])))
	return k == StreetKind.BRIDGE or k == StreetKind.TUNNEL


## Profile through the given heights [param fixed] ([station, y], by station).
static func _pinned(pts: Array[Vector3], fixed: Array, between: Callable) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i: int in fixed.size() - 1:
		var piece := StreetKindCut.between(pts, float(fixed[i][0]), float(fixed[i + 1][0]))
		if piece.size() < 2:
			continue
		piece[0].y = float(fixed[i][1])
		piece[piece.size() - 1].y = float(fixed[i + 1][1])
		var prof: Array[Vector3] = between.call(piece)
		out.append_array(prof.slice(0 if out.is_empty() else 1))
	return out


## Shortest ramp the given heights need at grade [param limit], as [needed, available] of
## the tightest pair (m).
static func ramp(fixed: Array, limit: float) -> Array:
	var worst := [0.0, INF]
	for i: int in fixed.size() - 1:
		var run := float(fixed[i + 1][0]) - float(fixed[i][0])
		var need := absf(float(fixed[i + 1][1]) - float(fixed[i][1])) / maxf(limit, 1e-4)
		if need - run > float(worst[0]) - float(worst[1]):
			worst = [need, run]
	return worst
