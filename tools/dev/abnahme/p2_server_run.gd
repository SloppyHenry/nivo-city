extends RefCounted
## Body of `p2_server.gd` (loaded once the autoloads stand).

var tree: SceneTree
var ok := 0
var total := 0


func run(scene_tree: SceneTree, dir: String) -> int:
	tree = scene_tree
	var t0 := Time.get_ticks_usec()
	var city := ServerCity.new()
	tree.root.add_child(city)
	city.build(dir, func() -> float: return 43200.0)
	print("P2S MESSUNG aufbau_ms=%.0f" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	var plan: StreetPlanData = city.streets.plan
	var fixed := plan.roads.filter(func(r: StreetPlanData.Poly) -> bool: return r.fixed).size()
	check("Profile aus der Datei", fixed == plan.roads.size(), "%d/%d" % [fixed, plan.roads.size()])
	var g: StreetGraph = city.streets.graph
	var bad := 0
	for n: Vector3 in g.nodes:
		bad += 1 if Vector2(n.x, n.z).distance_to(Vector2(0, 50)) < 3.0 else 0
	check("Kein Knoten unter der Überführung", bad == 0, str(bad))
	var road: RoadHeight = city.life.road
	_near(road, Vector2(0, 50), 20.0, "Brücke oben")
	_near(road, Vector2(0, 50), 12.0, "Straße darunter")
	var tunnel := P2Checks.poly_at(plan, Vector2(300, -300))
	if tunnel != null:
		_near(road, Vector2(300, -300), StreetKindCut.at(tunnel.points, 260.0)[0].y, "im Tunnel")
	await _cars(city, plan)
	print("P2S ERGEBNIS %d/%d" % [ok, total])
	return 0 if ok == total else 1


## Road height the server's cars use at [param p] near the level [param want].
func _near(road: RoadHeight, p: Vector2, want: float, name: String) -> void:
	var y := road.height_at(p.x, p.y, want)
	check("Fahrbahnhöhe %s" % name, absf(y - want) < 0.5, "%.2f / %.2f" % [y, want])


## After a while of simulation, cars on bridge and tunnel lines run at street height.
func _cars(city: ServerCity, plan: StreetPlanData) -> void:
	for i: int in 900:
		await tree.process_frame
	var worst := 0.0
	var on := 0
	for v: Vehicle in city.life.vehicles.vehicles:
		var p := v.position
		var best := INF
		for r: StreetPlanData.Poly in plan.roads:
			best = minf(
				best, absf(p.y - P2Drive._street_y(r, Vector2(p.x, p.z))) + _off(r, p) * 10.0
			)
		if best < INF:
			on += 1
			worst = maxf(worst, best)
	print("P2S MESSUNG autos=%d" % on)
	check(
		"Autos des Servers auf Straßenhöhe",
		on > 0 and worst < 1.0,
		"%d Autos, max %.2f m" % [on, worst]
	)


static func _off(r: StreetPlanData.Poly, p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	var best := INF
	for i: int in r.points.size() - 1:
		var a := Vector2(r.points[i].x, r.points[i].z)
		var b := Vector2(r.points[i + 1].x, r.points[i + 1].z)
		best = minf(best, Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q))
	return maxf(best - StreetGraph.ROAD_WIDTH[maxi(r.cls, 0)], 0.0)


func check(name: String, cond: bool, info: String = "") -> void:
	total += 1
	ok += 1 if cond else 0
	print("P2S %s %s %s" % ["ok" if cond else "FEHLER", name, info])
