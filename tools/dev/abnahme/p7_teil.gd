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
			var n := _diff(_keys(a), _keys(b))
			if n > 0:
				_show(label, _keys(a), _keys(b))
			diff += n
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
		"fenster": windows.size(),
		"gleich": same,
		"max": worst,
		"wo": at,
		"ms_median": mid,
		"ms_max": top
	}


## Editor state after the background pass: the cells of all [windows] from the partial
## rebuild (the rest from the full build, as after loading), then one [RoadExact] pass.
## Returns {"zellen", "getauscht", "abweichend", "ms"}; "abweichend" must be 0.
static func after_exact(plan: StreetPlanData, windows: Array[Rect2]) -> Dictionary:
	var ground := GroundHeight.new()
	var full := _cells_of(RoadSurfaces.build_plan(plan, ground))
	var cells := full.duplicate()
	for rect: Rect2 in windows:
		var part := _cells_of(RoadRebuild.build_window(plan, ground, rect))
		for c: Vector2i in cells.keys():
			if rect.has_point(RoadStore.cell_rect(c).get_center()):
				cells.erase(c)
		for c: Vector2i in part:
			if rect.has_point(RoadStore.cell_rect(c).get_center()):
				cells[c] = part[c]
	var p := RoadExact.Pass.new()
	p.plan = plan
	p.ground = ground
	p.cells = cells.duplicate()
	RoadExact.run(p)
	for c: Vector2i in p.diff:
		if (p.diff[c] as Dictionary).is_empty():
			cells.erase(c)
		else:
			cells[c] = p.diff[c]
	var bad := 0
	for c: Vector2i in full:
		if not RoadCellCompare.same(full[c], cells.get(c, {})):
			bad += 1
	for c: Vector2i in cells:
		if not full.has(c) and not RoadCellCompare.same({}, cells[c]):
			bad += 1
	return {"zellen": full.size(), "getauscht": p.diff.size(), "abweichend": bad, "ms": p.ms}


static func _cells_of(surfs: Dictionary) -> Dictionary:
	var out := {}
	for label: String in surfs:
		var split := SurfaceCells.split(surfs[label], RoadStore.CELL)
		for c: Vector2i in split:
			if (split[c] as StreetMesher.Surface).tris == 0:
				continue
			if not out.has(c):
				out[c] = {}
			(out[c] as Dictionary)[label] = split[c]
	return out


static func _keys(s: StreetMesher.Surface) -> Dictionary:
	var out := {}
	for v: Vector3 in s.verts:
		out[Vector3i(roundi(v.x * 1000.0), roundi(v.y * 1000.0), roundi(v.z * 1000.0))] = true
	return out


## A few vertices only in the partial (T) or only in the full build (V).
static func _show(label: String, a: Dictionary, b: Dictionary) -> void:
	var shown := 0
	for pair: Array in [[a, b, "T"], [b, a, "V"]]:
		for k: Vector3i in pair[0]:
			if not (pair[1] as Dictionary).has(k) and shown < 6:
				print("P7 TEIL PUNKT %s %s %s" % [label, pair[2], Vector3(k) / 1000.0])
				shown += 1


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


## Edges within [d] m of [at] in the whole graph and in the partial graph of the window
## around [at], with conflict and no-ribbon flags.
static func probe(plan: StreetPlanData, at: Vector2, d: float) -> void:
	var cell := RoadStore.cell_of(at)
	var rect := RoadRebuild.windows({cell: true})[0]
	var sub := RoadSubPlan.make(plan, rect, RoadRebuild.RIM)
	print("P7 KANTE teilplan strassen=%d von %d" % [sub.roads.size(), plan.roads.size()])
	for k: int in 3:
		var t0 := Time.get_ticks_usec()
		var gw := StreetGraph.build(plan)
		var t1 := Time.get_ticks_usec()
		StreetJunction.junction_data(gw)
		StreetJunction.clusters(gw)
		var t2 := Time.get_ticks_usec()
		var gs := StreetGraph.build(sub)
		StreetJunction.junction_data(gs)
		var t3 := Time.get_ticks_usec()
		print(
			(
				"P7 KANTE ms graph=%.0f knoten=%.0f teil=%.0f"
				% [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0]
			)
		)
	for pair: Array in [["V", plan], ["T", sub]]:
		var g := StreetGraph.build(pair[1])
		var jd := StreetJunction.junction_data(g)
		var all: Array[int] = []
		all.assign(range(g.edges.size()))
		var bad := StreetSweepConflicts.find(g, all, jd)
		var gone := StreetSweep.no_ribbon(g)
		for i: int in g.edges.size():
			var e := g.edges[i]
			if StreetGraph.polyline_distance(at, e.points) > d:
				continue
			print(
				(
					"P7 KANTE %s #%d cls=%d %s -> %s n=%d len=%.1f bad=%s gone=%s"
					% [
						pair[0],
						i,
						e.cls,
						e.points[0],
						e.points[e.points.size() - 1],
						e.points.size(),
						StreetMesher.path_length(e.points),
						bad.has(i),
						gone.has(i)
					]
				)
			)


## Editor steps: for [n] roads spread over the plan, the cells along the road are rebuilt
## like after an edit (windows in parallel, [RoadRebuild.start]). Returns median and
## maximum of the step time in ms and the mean number of windows.
static func steps(plan: StreetPlanData, n: int) -> Dictionary:
	var ground := GroundHeight.new()
	var rb := RoadRebuild.new()
	var ms: Array[float] = []
	var wins := 0
	var stride := maxi(1, plan.roads.size() / maxi(1, n))
	for k: int in range(0, plan.roads.size(), stride):
		var line := PackedVector2Array()
		for v: Vector3 in plan.roads[k].points:
			line.append(Vector2(v.x, v.z))
		var t0 := Time.get_ticks_usec()
		var job := rb.start(plan, ground, RoadRebuild.dirty_cells([line]))
		if job.task >= 0:
			WorkerThreadPool.wait_for_group_task_completion(job.task)
		ms.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		wins += job.wins.size()
	ms.sort()
	return {
		"schritte": ms.size(),
		"ms_median": ms[ms.size() / 2],
		"ms_max": ms[ms.size() - 1],
		"fenster_mittel": float(wins) / float(ms.size())
	}
