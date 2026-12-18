class_name P7Teil
extends RefCounted
## Partial rebuild against the full build ([RoadRebuild.build_window] vs the full surfaces
## clipped to the same window): vertices of asphalt, sidewalk and curb compared to 1 mm.

const LABELS: Array[String] = ["Asphalt", "Gehweg", "Kantstein"]


## Per window: number of vertices only in one of the two builds. Returns
## {"fenster", "gleich", "max", "wo"} and prints one line per differing window.
static func compare(plan: StreetPlanData, windows: Array[Rect2]) -> Dictionary:
	var ground := GroundHeight.new()
	var full := RoadSurfaces.build_plan(plan, ground)
	var same := 0
	var worst := 0
	var at := Rect2()
	var ms: Array[float] = []
	for rect: Rect2 in windows:
		var t0 := Time.get_ticks_usec()
		var part := RoadRebuild.build_window(plan, ground, rect)
		ms.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		var diff := 0
		for label: String in LABELS:
			var a: StreetMesher.Surface = part.get(label, StreetMesher.Surface.new())
			var b := SurfaceCells.to_rect(full.get(label, StreetMesher.Surface.new()), rect)
			diff += _diff(_keys(a), _keys(b))
		if diff == 0:
			same += 1
			continue
		print("P7 TEIL FENSTER %s abweichend=%d" % [rect, diff])
		if diff > worst:
			worst = diff
			at = rect
	ms.sort()
	var mid := ms[ms.size() / 2] if not ms.is_empty() else 0.0
	var top := ms[ms.size() - 1] if not ms.is_empty() else 0.0
	return {
		"fenster": windows.size(), "gleich": same, "max": worst, "wo": at,
		"ms_median": mid, "ms_max": top
	}


static func _keys(s: StreetMesher.Surface) -> Dictionary:
	var out := {}
	for v: Vector3 in s.verts:
		out[Vector3i(roundi(v.x * 1000.0), roundi(v.y * 1000.0), roundi(v.z * 1000.0))] = true
	return out


static func _diff(a: Dictionary, b: Dictionary) -> int:
	var n := 0
	for k: Vector3i in a:
		if not b.has(k):
			n += 1
	for k: Vector3i in b:
		if not a.has(k):
			n += 1
	return n


## Windows (2 × 2 cells) along the roads of [plan], every [stride]-th.
static func windows_of(plan: StreetPlanData, stride: int) -> Array[Rect2]:
	var cells := {}
	for r: StreetPlanData.Poly in plan.roads:
		for p: Vector3 in r.points:
			cells[RoadStore.cell_of(Vector2(p.x, p.z))] = true
	var wins := RoadRebuild.windows(cells)
	var out: Array[Rect2] = []
	for k: int in range(0, wins.size(), maxi(1, stride)):
		out.append(wins[k])
	return out
