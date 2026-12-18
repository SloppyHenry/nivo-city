class_name P2Checks
extends RefCounted
## Checks and pictures of the bridge and tunnel run ([code]p2_run.gd[/code]): kinds, terrain
## under bridges and over tunnels, piers, no junction under the overpass, portals,
## underground view, the player car through the tunnel and over the bridges.

var r: Object


func _init(run: Object) -> void:
	r = run


func run_all() -> void:
	var plan: StreetPlanData = r.roads.editor.plan
	var f: HeightField = r.terrain.field
	_river(plan, f)
	_overpass(plan)
	_tunnel(plan, f)
	await _pictures()
	await P2Drive.new(r).run_all()


## Stretches per kind of the whole plan in m (rounded), for comparing after loading.
static func kind_lengths(plan: StreetPlanData) -> Array[int]:
	var out: Array[int] = [0, 0, 0, 0]
	for p: StreetPlanData.Poly in plan.roads:
		for k: int in 4:
			out[k] += roundi(StreetKind.length_of(p.kinds, k))
	return out


static func poly_at(plan: StreetPlanData, p: Vector2) -> StreetPlanData.Poly:
	for poly: StreetPlanData.Poly in plan.roads:
		for i: int in poly.points.size() - 1:
			var a := Vector2(poly.points[i].x, poly.points[i].z)
			var b := Vector2(poly.points[i + 1].x, poly.points[i + 1].z)
			if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < 1.0:
				return poly
	return null


func _river(plan: StreetPlanData, f: HeightField) -> void:
	var p := poly_at(plan, Vector2(P2Map.RIVER_X, -50))
	r.check("Straße über dem Fluss gefunden", p != null)
	if p == null:
		return
	var s := float(P2Map.RIVER_X + 400.0)
	var y := StreetKindCut.at(p.points, s)[0].y as float
	r.check("Fluss: Brücke", StreetKind.at(p.kinds, s) == StreetKind.BRIDGE)
	r.check(
		"Fluss: Lichtraum", y >= P2Map.LEVEL + 4.9, "Straße %.2f, Spiegel %.2f" % [y, P2Map.LEVEL]
	)
	var c := ConformedHeight.create(plan, f)
	var g := c.height_at(P2Map.RIVER_X, -50)
	r.check("Fluss: kein Damm", absf(g - f.height_at(P2Map.RIVER_X, -50)) < 0.3, "%.2f" % g)
	var piers := _piers(plan, p)
	var wet := 0
	for q: Vector3 in piers:
		wet += 1 if f.is_water_at(q.x, q.z) else 0
	r.check("Fluss: Pfeiler nicht im Wasser", wet == 0, "%d Pfeiler, %d nass" % [piers.size(), wet])
	print("P2 MESSUNG fluss_bruecke_m=%.0f" % StreetKind.length_of(p.kinds, StreetKind.BRIDGE))


## Pier places of the bridge stretches of [param p] (as [BridgeMesher] picks them).
func _piers(plan: StreetPlanData, p: StreetPlanData.Poly) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for run: Array in StreetKind.runs(p.kinds, StreetKind.BRIDGE):
		var blocked := PackedByteArray()
		var s := float(run[0])
		while s <= float(run[1]):
			blocked.append(1 if plan.kind_index.blocked(StreetKindCut.at(p.points, s)[0]) else 0)
			s += BridgeMesher.STEP
		var len := float(run[1]) - float(run[0])
		var st: PackedFloat32Array = ClassDB.class_call_static(
			StreetKind.NATIVE, &"piers", len, BridgeMesher.STEP, blocked
		)
		for x: float in st:
			out.append(StreetKindCut.at(p.points, float(run[0]) + x)[0])
	return out


func _overpass(plan: StreetPlanData) -> void:
	var over := poly_at(plan, Vector2(-30, 50))
	var under := poly_at(plan, Vector2(0, -100))
	r.check("Überführung gefunden", over != null and under != null and over != under)
	if over == null or under == null:
		return
	var yo := StreetKindCut.at(over.points, 60.0)[0].y as float
	print("P2 MESSUNG ueberfuehrung_hoehe=%.2f" % yo)
	r.check("Überführung: Höhenabstand ≥ 5 m", yo - r.Y >= 5.0, "%.2f m" % (yo - r.Y))
	r.check("Überführung: Brücke", StreetKind.at(over.kinds, 60.0) == StreetKind.BRIDGE)
	var g := StreetGraph.build(plan)
	var bad := 0
	for n: int in g.nodes.size():
		if Vector2(g.nodes[n].x, g.nodes[n].z).distance_to(Vector2(0, 50)) < 3.0:
			bad += 1
	r.check("Überführung: kein Knoten an der Querung", bad == 0, str(bad))
	var under_y := StreetKindCut.at(under.points, 200.0)[0].y as float
	r.check("Unten: Straße am Boden", absf(under_y - r.Y) < 0.5, "%.2f" % under_y)


func _tunnel(plan: StreetPlanData, f: HeightField) -> void:
	var p := poly_at(plan, Vector2(300, -300))
	r.check("Straße durch den Berg gefunden", p != null)
	if p == null:
		return
	var t := StreetKind.length_of(p.kinds, StreetKind.TUNNEL)
	r.check("Berg: Tunnel", t > 100.0, "%.0f m" % t)
	var portals := TunnelPortal.of_line(p, f)
	r.check("Berg: zwei Portale", portals.size() == 2, str(portals.size()))
	var c := ConformedHeight.create(plan, f)
	var top := c.height_at(300, -300)
	r.check(
		"Berg: Gelände über dem Tunnel bleibt",
		absf(top - f.height_at(300, -300)) < 0.05,
		"%.1f" % top
	)
	for q: Dictionary in portals:
		var front: Vector3 = (
			(q["pos"] as Vector3)
			- Vector3((q["dir"] as Vector2).x, 0, (q["dir"] as Vector2).y) * 5.0
		)
		print(
			(
				"P2 MESSUNG portal vorne: strasse=%.1f boeschung=%.1f natur=%.1f mesh=%.1f"
				% [
					front.y,
					c.height_at(front.x, front.z),
					f.height_at(front.x, front.z),
					_mesh_y(front)
				]
			)
		)
	var road := StreetKindCut.at(p.points, 260.0)[0].y as float
	print("P2 MESSUNG tunnel_m=%.0f strasse_mitte=%.1f gelaende=%.1f" % [t, road, top])


func _pictures() -> void:
	r.look(Vector2(-60, -100), 620.0)
	await r.shot("weit")
	r.look(Vector2(P2Map.RIVER_X, -50), 70.0)
	await r.shot("fluss_nah")
	r.look(Vector2(0, 50), 60.0)
	await r.shot("ueberfuehrung_nah")
	var mouth := TunnelPortal.of_plan(r.roads.editor.plan, r.terrain.field)
	if not mouth.is_empty():
		var m: Vector3 = mouth[0]["pos"]
		await r.side_shot(m + Vector3(-45, 14, 22), m + Vector3(0, 4, 0), "portal_nah")
	await r.side_shot(Vector3(-60, 26, -10), Vector3(0, 16, 50), "ueberfuehrung_seite")
	await r.side_shot(Vector3(-250, 22, -110), Vector3(P2Map.RIVER_X, 12, -50), "fluss_seite")
	await r.key(KEY_O)
	r.check("Taste O: Untergrund an", r.terrain.view.is_underground())
	r.look(Vector2(300, -300), 260.0)
	await r.shot("untergrund")
	await r.bar_button("Untergrund")
	r.check("Leiste: Untergrund aus", not r.terrain.view.is_underground())


## Height of the visible terrain mesh at [param p] (nearest vertex).
func _mesh_y(p: Vector3) -> float:
	var best := INF
	var y := NAN
	for n: Node in r.terrain.view.get_children():
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for q: Vector3 in v:
			var d := Vector2(q.x - p.x, q.z - p.z).length_squared()
			if d < best:
				best = d
				y = q.y + TerrainMesh.SINK
	return y
