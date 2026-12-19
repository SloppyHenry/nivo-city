extends RefCounted
## Run of `p7_quick.gd`.


func run(tree: SceneTree) -> void:
	var plan := P7PlanDump.load_plan()
	if plan == null:
		print("P7 QUICK kein Plan: erst p7_strassen_engine.gd -- tag neontal")
		return
	var t := Time.get_ticks_usec()
	var graph := StreetGraph.build(plan)
	var meshes := StreetMesher.build(graph, plan)
	var ms := float(Time.get_ticks_usec() - t) / 1000.0
	var plazas := StreetPlazas.build(graph, plan)
	var res := StreetSeamCheck.run(graph, meshes, [plazas.paved])
	print("P7 QUICK ms=%.0f sweep=%s %s" % [ms, StreetSweep.wanted(), StreetSeamCheck.line(res)])
	for n: String in StreetSeamCheck.NAMES:
		if n.begins_with("breite") or n == "knick_grad":
			continue
		for spot: Vector3 in res[n][3]:
			print("P7 QUICK STELLE %s %.3f bei (%.1f, %.1f)" % [n, spot.y, spot.x, spot.z])
	var sz: P7Szene = null
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("teil"):
			var stride := int(a.substr(5)) if a.length() > 5 else 1
			var t0 := Time.get_ticks_usec()
			var cmp := P7Teil.compare(plan, P7Teil.windows_of(plan, stride))
			print("P7 TEIL %s ms=%.0f" % [cmp, float(Time.get_ticks_usec() - t0) / 1000.0])
			var ex := P7Teil.after_exact(plan, P7Teil.windows_of(plan, stride))
			print("P7 EXAKT %s" % ex)
		if a == "schritte":
			print("P7 SCHRITTE %s" % P7Teil.steps(plan, 20))
		if a == "plazas":
			for pz: StreetPlanData.Plaza in plan.plazas:
				print(
					(
						"P7 PLAZA %s %s %s r=%.1f rx=%.1f ry=%.1f"
						% [pz.name, pz.center, pz.kind, pz.radius, pz.rx, pz.ry]
					)
				)
		if a.begins_with("kante@"):
			var k := a.substr(6).split(",")
			P7Teil.probe(plan, Vector2(float(k[0]), float(k[1])), float(k[2]))
		if a.begins_with("ring@"):
			var u := a.substr(5).split(",")
			_ring(graph, Vector2(float(u[0]), float(u[1])))
		if a.begins_with("ovl@"):
			var o := a.substr(4).split(",")
			_overlaps(meshes, Vector2(float(o[0]), float(o[1])), float(o[2]))
		if a.begins_with("tri@"):
			var w := a.substr(4).split(",")
			_dump(meshes, Vector2(float(w[0]), float(w[1])), float(w[2]))
		if a.begins_with("top@"):
			if sz == null:
				sz = P7Szene.new(tree)
				sz.add_streets(meshes, StreetMarkings.build(graph, plan))
				sz.add(plazas.paved, NeonPalette.SIDEWALK, 0.2)
			var v := a.substr(4).split(",")
			var at := Vector3(
				float(v[0]), _y(graph, Vector2(float(v[0]), float(v[1]))), float(v[1])
			)
			await sz.top("quick_%s_%s" % [v[0], v[1]], at, float(v[2]))


static func _y(graph: StreetGraph, p: Vector2) -> float:
	var best := INF
	var y := 0.0
	for n: Vector3 in graph.nodes:
		var d := Vector2(n.x, n.z).distance_squared_to(p)
		if d < best:
			best = d
			y = n.y
	return y


## Small triangles (area < 0.01 m²) of all layers within [r] of [p].
static func _dump(meshes: StreetMesher.MeshSet, p: Vector2, r: float) -> void:
	for pair: Array in [["asph", meshes.asphalt], ["curb", meshes.curb], ["walk", meshes.sidewalk]]:
		var s: StreetMesher.Surface = pair[1]
		for t: int in range(0, s.indices.size(), 3):
			var a := s.verts[s.indices[t]]
			var b := s.verts[s.indices[t + 1]]
			var c := s.verts[s.indices[t + 2]]
			var m := (a + b + c) / 3.0
			var area := (b - a).cross(c - a).length() * 0.5
			if Vector2(m.x, m.z).distance_to(p) < r and (area < 0.01 or r < 1.5):
				print("P7 TRI %s %.5f %s %s %s" % [pair[0], area, a, b, c])


## Outline of the junction cluster nearest to [p]: vertices with mouth tags.
static func _ring(graph: StreetGraph, p: Vector2) -> void:
	var was := StreetSweep.begin(graph, StreetSweep.wanted())  # junctions as the mesh sees them
	var jd := StreetJunction.junction_data(graph)
	var best: StreetJunction.Cluster = null
	var dist := INF
	for cl: StreetJunction.Cluster in StreetJunction.clusters(graph):
		for poly: PackedVector2Array in cl.asphalt:
			for v: Vector2 in poly:
				if v.distance_to(p) < dist:
					dist = v.distance_to(p)
					best = cl
	var mouths := StreetJunctionMesh.mouths_of(graph, best, jd)
	for poly: PackedVector2Array in best.asphalt:
		var ring := StreetPolygons.clean(poly)
		var tags := StreetJunctionMesh._snap(ring, mouths)
		for j: int in ring.size():
			print("P7 RING %d %s tag %d" % [j, ring[j], tags[j]])
	StreetSweep.finish(graph, was)


## Overlapping triangle pairs of one layer within [r] of [p].
static func _overlaps(meshes: StreetMesher.MeshSet, p: Vector2, r: float) -> void:
	for pair: Array in [["asph", meshes.asphalt], ["curb", meshes.curb], ["walk", meshes.sidewalk]]:
		var s: StreetMesher.Surface = pair[1]
		var tris: Array = []
		for t: int in range(0, s.indices.size(), 3):
			var q := PackedVector2Array()
			var m := Vector2.ZERO
			for j: int in 3:
				var v := s.verts[s.indices[t + j]]
				q.append(Vector2(v.x, v.z))
				m += Vector2(v.x, v.z) / 3.0
			if m.distance_to(p) < r:
				tris.append(q)
		for i: int in tris.size():
			for j: int in range(i + 1, tris.size()):
				for part: PackedVector2Array in Geometry2D.intersect_polygons(tris[i], tris[j]):
					var ar := StreetPolygons.area(part)
					if ar > 0.001:
						print("P7 OVL %s %.4f %s | %s" % [pair[0], ar, tris[i], tris[j]])
