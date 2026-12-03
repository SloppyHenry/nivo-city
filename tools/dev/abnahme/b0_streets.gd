extends SceneTree
## B0-Spike, Messung 1: Neubau-Zeit der Straßen, ganze Stadt gegen Kachel (128 m).
## Start: godot --headless --path . --script tools/dev/abnahme/b0_streets.gd
## Reine Messung, ändert nichts am Spiel. Zeiten in ms (Median aus REPEAT Läufen).

const PLAN := "res://resources/city/street_plan.json"
const TILE := 128.0
const REPEAT := 3


func _initialize() -> void:
	var t0 := Time.get_ticks_usec()
	var ground: GroundHeight = TerrainHeight.for_plan(PLAN)
	var t1 := Time.get_ticks_usec()
	var plan := StreetPlanData.load_file(PLAN, ground)
	var t2 := Time.get_ticks_usec()
	if ground is TerrainHeight:
		ground = ConformedHeight.create(plan, ground)
	var t3 := Time.get_ticks_usec()
	print(
		(
			"B0 ground=%.1f load=%.1f conform=%.1f roads=%d"
			% [_ms(t0, t1), _ms(t1, t2), _ms(t2, t3), plan.roads.size()]
		)
	)
	var full := _median(func() -> Dictionary: return _build(plan, ground))
	_report("GANZE STADT", full)
	var graph: StreetGraph = _build(plan, ground)["graph"]
	var tiles := _tile_counts(graph)
	var core: Vector2i = _pick(tiles, true)
	var outer: Vector2i = _pick(tiles, false)
	print(
		(
			"B0 kacheln=%d (nichtleer) kern=%s (%d Kanten) aussen=%s (%d Kanten)"
			% [tiles.size(), core, tiles[core], outer, tiles[outer]]
		)
	)
	for pair: Array in [["KERN", core], ["AUSSEN", outer]]:
		var rect := _rect(pair[1])
		var sub := B0SubPlan.sub_plan(plan, rect, false)
		var res := _median(func() -> Dictionary: return _build(sub, ground))
		_report("%s ganze-Polylinien" % pair[0], res)
		var clip := B0SubPlan.sub_plan(plan, rect, true)
		var res2 := _median(func() -> Dictionary: return _build(clip, ground))
		_report("%s geclippt" % pair[0], res2)
		_profile(clip)
	_action(plan, ground, graph, core)
	quit()


## Eine Bau-Aktion: nur Umgebung eines Knotens (Rechteck 48 m + 25 m Rand) neu bauen.
func _action(
	plan: StreetPlanData, ground: GroundHeight, graph: StreetGraph, tile: Vector2i
) -> void:
	var best := -1
	var deg := 0
	for n: int in graph.nodes.size():
		if _tile_of(graph.nodes[n]) == tile and graph.degree_of(n) > deg:
			deg = graph.degree_of(n)
			best = n
	var c := Vector2(graph.nodes[best].x, graph.nodes[best].z)
	var rect := Rect2(c - Vector2(24, 24), Vector2(48, 48))
	var clip := B0SubPlan.sub_plan(plan, rect, true, 25.0)
	var res := _median(func() -> Dictionary: return _build(clip, ground))
	_report("AKTION um Knoten (Grad %d)" % deg, res)


func _ms(a: int, b: int) -> float:
	return float(b - a) / 1000.0


## Ein Bauvorgang wie [StreetBuilder.build], getrennt in Rechnen und Mesh-Erzeugung.
func _build(plan: StreetPlanData, ground: GroundHeight) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var graph := StreetGraph.build(plan)
	var t1 := Time.get_ticks_usec()
	var meshes := StreetMesher.build(graph, plan)
	var t2 := Time.get_ticks_usec()
	var marks := StreetMarkings.build(graph, plan)
	var plazas := StreetPlazas.build(graph, plan)
	var t3 := Time.get_ticks_usec()
	var extra := [
		PathMesher.build(plan),
		StairsMesher.build(plan),
		BridgeMesher.build(graph, ground),
		TrackMesher.build(plan)
	]
	var t4 := Time.get_ticks_usec()
	var surfs: Array = [
		meshes.asphalt,
		meshes.sidewalk,
		meshes.curb,
		marks.white,
		marks.yellow,
		marks.median,
		plazas.paved
	]
	var tris := 0
	for s: StreetMesher.Surface in surfs:
		tris += s.tris
		_to_mesh(s)
	var t5 := Time.get_ticks_usec()
	return {
		"graph": graph,
		"extra": extra.size(),
		"tris": tris,
		"edges": graph.edges.size(),
		"t": [_ms(t0, t1), _ms(t1, t2), _ms(t2, t3), _ms(t3, t4), _ms(t4, t5)],
	}


func _to_mesh(surf: StreetMesher.Surface) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if surf.tris == 0:
		return mesh
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = surf.verts
	arrays[Mesh.ARRAY_TEX_UV] = surf.uvs
	arrays[Mesh.ARRAY_INDEX] = surf.indices
	arrays[Mesh.ARRAY_NORMAL] = TerrainMesh.normals(surf.verts, surf.indices)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _median(fn: Callable) -> Dictionary:
	var runs: Array[Dictionary] = []
	for i: int in REPEAT:
		runs.append(fn.call())
	var out: Dictionary = runs[0].duplicate()
	var cols: Array = []
	for k: int in 5:
		var vals: Array[float] = []
		for r: Dictionary in runs:
			vals.append(r["t"][k])
		vals.sort()
		cols.append(vals[vals.size() / 2])
	out["t"] = cols
	return out


func _report(label: String, r: Dictionary) -> void:
	var t: Array = r["t"]
	var sum := 0.0
	for v: float in t:
		sum += v
	print(
		(
			"B0 %s: kanten=%d tris=%d | graph=%.1f mesher=%.1f marks+plazas=%.1f "
			+ (
				"pfade/treppen/bruecken/gleise=%.1f meshbau=%.1f | rechnen=%.1f summe=%.1f ms"
				% [label, r["edges"], r["tris"], t[0], t[1], t[2], t[3], t[4], sum - t[4], sum]
			)
		)
	)


func _tile_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.z / TILE))


func _rect(t: Vector2i) -> Rect2:
	return Rect2(Vector2(t) * TILE, Vector2(TILE, TILE))


func _tile_counts(graph: StreetGraph) -> Dictionary:
	var out := {}
	for e: StreetGraph.Edge in graph.edges:
		var mid := e.points[e.points.size() / 2]
		var t := _tile_of(mid)
		out[t] = int(out.get(t, 0)) + 1
	return out


## Kern: Kachel mit den meisten Kanten; Außen: nichtleere Kachel mit wenigen Kanten, weit von der Mitte.
func _pick(tiles: Dictionary, dense: bool) -> Vector2i:
	var best := Vector2i.ZERO
	var score := -1e9
	for t: Vector2i in tiles:
		var n: int = tiles[t]
		var dist := (Vector2(t) * TILE).length()
		var s := float(n) if dense else (dist - float(n) * 200.0 if n >= 2 else -1e9)
		if s > score:
			score = s
			best = t
	return best


## Wo steckt der Mesher-Aufwand? Verbünde (Kreuzungsflächen) gegen den Rest (Ribbons, Clipping).
func _profile(plan: StreetPlanData) -> void:
	var graph := StreetGraph.build(plan)
	var a := Time.get_ticks_usec()
	StreetJunction.junction_data(graph)
	var b := Time.get_ticks_usec()
	var cls := StreetJunction.clusters(graph)
	var c := Time.get_ticks_usec()
	StreetMesher.build(graph, plan)
	var d := Time.get_ticks_usec()
	_profile_mesher(graph)
	print(
		(
			"B0   profil: junction_data(kalt)=%.1f clusters(warm)=%.1f (%d) mesher gesamt(warm)=%.1f ms"
			% [_ms(a, b), _ms(b, c), cls.size(), _ms(c, d)]
		)
	)


## Spiegel von [StreetMesher.build] mit Zeitnahme je Abschnitt (nur Messzweck).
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
			"B0   mesher-profil: ribbons=%.1f verbuende=%.1f layered a=%.1f s=%.1f c=%.1f "
			+ (
				"clip gehweg=%.1f clip kantstein=%.1f ms; cutter-tris=%d"
				% [
					_ms(t[0], t[1]),
					_ms(t[1], t[2]),
					_ms(t[2], t[3]),
					_ms(t[3], t[4]),
					_ms(t[4], t[5]),
					_ms(t[5], t[6]),
					_ms(t[6], t[7]),
					cut_a.size()
				]
			)
		)
	)
