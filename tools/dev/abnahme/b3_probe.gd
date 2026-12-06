extends SceneTree
## Preliminary experiment: where does the time go in a dense window (64 m, margin 24 m)?


func _initialize() -> void:
	var ground := GroundHeight.new()
	var plan := StreetPlanData.load_file(MapSource.LEGACY_PLAN, ground)
	var worst := Rect2()
	var worst_ms := 0.0
	for cx: int in range(-10, 10, 2):
		for cz: int in range(-10, 10, 2):
			var rect := Rect2(Vector2(cx, cz) * 32.0, Vector2(64, 64))
			var t0 := Time.get_ticks_usec()
			RoadRebuild.build_window(plan, ground, rect)
			var ms := float(Time.get_ticks_usec() - t0) / 1000.0
			if ms > worst_ms:
				worst_ms = ms
				worst = rect
	print("PROBE schlimmstes Fenster ", worst, " ", worst_ms, " ms")
	for k: int in 3:
		_parts(plan, ground, worst)
	quit()


func _parts(plan: StreetPlanData, ground: GroundHeight, rect: Rect2) -> void:
	var t: Array[int] = [Time.get_ticks_usec()]
	var sub := RoadSubPlan.make(plan, rect, RoadRebuild.RIM)
	t.append(Time.get_ticks_usec())
	var graph := StreetGraph.build(sub)
	t.append(Time.get_ticks_usec())
	var tj := Time.get_ticks_usec()
	StreetJunction.junction_data(graph)
	var tj2 := Time.get_ticks_usec()
	var cls := StreetJunction.clusters(graph)
	_profile_mesher(graph)
	var m := StreetMesher.build(graph, sub)
	print(
		(
			"PROBE   junction_data %.1f ms, verbuende %d, mesher danach %.1f"
			% [float(tj2 - tj) / 1000.0, cls.size(), float(Time.get_ticks_usec() - tj2) / 1000.0]
		)
	)
	t.append(Time.get_ticks_usec())
	StreetMarkings.build(graph, sub)
	t.append(Time.get_ticks_usec())
	StreetPlazas.build(graph, sub)
	t.append(Time.get_ticks_usec())
	PathMesher.build(sub)
	StairsMesher.build(sub)
	BridgeMesher.build(graph, ground)
	TrackMesher.build(sub)
	t.append(Time.get_ticks_usec())
	var names := ["subplan", "graph", "mesher", "markings", "plazas", "rest"]
	var s := "PROBE kanten %d tris %d:" % [graph.edges.size(), m.asphalt.tris]
	for i: int in names.size():
		s += " %s %.1f" % [names[i], float(t[i + 1] - t[i]) / 1000.0]
	print(s)


## Mirror of [StreetMesher.build] with timing per section (for measuring only).
func _profile_mesher(graph: StreetGraph) -> void:
	var t: Array[int] = [Time.get_ticks_usec()]
	var ms := StreetMesher.MeshSet.new()
	var jd := StreetJunction.junction_data(graph)
	var gone := StreetJunction.absorbed(graph)
	var rbs: Array[StreetMesher.MeshSet] = []
	for i: int in graph.edges.size():
		if not gone.has(i):
			var rb := StreetMesher.MeshSet.new()
			StreetMesher._edge_ribbons(rb, graph.edges[i], i, jd)
			rbs.append(rb)
	t.append(Time.get_ticks_usec())
	var cut_a: Array = []
	var cut_b: Array = []
	var cut_c: Array = []
	var ys := {"a": PackedFloat32Array(), "b": PackedFloat32Array(), "c": PackedFloat32Array()}
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		StreetMesher._emit(ms.asphalt, graph, cl, cl.asphalt, StreetMesher.Y_OFFSET)
		StreetMesher._emit(ms.sidewalk, graph, cl, cl.sidewalk, 0.13)
		StreetMesher._emit(ms.curb, graph, cl, cl.curb, 0.18)
		StreetMesher._cutters(graph, cl, cl.asphalt, cut_c, ys["c"])
		StreetMesher._cutters(graph, cl, cl.asphalt, cut_a, ys["a"])
		StreetMesher._cutters(graph, cl, cl.hull, cut_b, ys["b"])
		StreetMesher._cutters(graph, cl, cl.curb, cut_c, ys["c"])
	t.append(Time.get_ticks_usec())
	var ra: Array = []
	var rs: Array = []
	var rc: Array = []
	for rb: StreetMesher.MeshSet in rbs:
		ra.append(rb.asphalt)
		rs.append(rb.sidewalk)
		rc.append(rb.curb)
	var lay := StreetClip.layered(ra, cut_a, ys["a"])
	t.append(Time.get_ticks_usec())
	var lay_s := StreetClip.layered(rs, cut_b, ys["b"])
	t.append(Time.get_ticks_usec())
	var lay_c := StreetClip.layered(rc, cut_c, ys["c"])
	t.append(Time.get_ticks_usec())
	var road := StreetClip.surface_tris(lay)
	var road_y := StreetClip.surface_heights(lay)
	StreetClip.clip_surface(lay_s, road, road_y)
	t.append(Time.get_ticks_usec())
	StreetClip.clip_surface(lay_c, road, road_y)
	t.append(Time.get_ticks_usec())
	print(
		(
			"PROBE mesher: ribbons %.1f verbuende %.1f layered a %.1f s %.1f c %.1f clipG %.1f clipK %.1f cutter %d"
			% [
				_ms(t[0], t[1]),
				_ms(t[1], t[2]),
				_ms(t[2], t[3]),
				_ms(t[3], t[4]),
				_ms(t[4], t[5]),
				_ms(t[5], t[6]),
				_ms(t[6], t[7]),
				cut_a.size() + cut_b.size() + cut_c.size()
			]
		)
	)


func _ms(a: int, b: int) -> float:
	return float(b - a) / 1000.0
