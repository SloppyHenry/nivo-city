class_name P2Drive
extends RefCounted
## Driving part of the bridge and tunnel run: a car pose ([CarPose], as player and traffic
## cars stand on the road) is moved metre by metre through the tunnel, over the river
## bridge, over the overpass and under it; its height must follow the street, not the
## terrain or the other level. Then the player car in play mode drives into the tunnel
## (picture from the driver's camera).

var r: Object


func _init(run: Object) -> void:
	r = run


func run_all() -> void:
	var road: RoadHeight = r.roads.get("_life").road
	var plan: StreetPlanData = r.roads.editor.plan
	_drive(road, plan, "Tunnel", Vector2(60, -300), Vector2(540, -300), Vector2(300, -300))
	_drive(
		road,
		plan,
		"Flussbrücke",
		Vector2(-380, -50),
		Vector2(-120, -50),
		Vector2(P2Map.RIVER_X, -50)
	)
	_drive(road, plan, "Überführung", Vector2(-190, 50), Vector2(190, 50), Vector2(0, 50))
	_drive(road, plan, "unter der Brücke", Vector2(0, -140), Vector2(0, 140), Vector2(0, 50))
	await _player_car()


## Moves a car from [param a] to [param b]; checks the height at [param probe] against the
## street there (the line the car started on).
func _drive(
	road: RoadHeight, plan: StreetPlanData, name: String, a: Vector2, b: Vector2, probe: Vector2
) -> void:
	var poly := P2Checks.poly_at(plan, a)
	if poly == null:
		r.check("%s: Straße gefunden" % name, false)
		return
	var probe_poly := P2Checks.poly_at(plan, probe + (b - a).normalized() * -30.0)
	var d := (b - a).normalized()
	var yaw := atan2(d.x, d.y)
	var y := _street_y(poly, a)
	var worst := 0.0
	var at_probe := NAN
	var n := ceili(a.distance_to(b))
	for i: int in n + 1:
		var p := a + d * float(i)
		var pose := CarPose.solve(road, p, yaw, y)
		y = pose.x
		worst = maxf(worst, _off_road(plan, p, y))
		if p.distance_to(probe) < 0.6:
			at_probe = y
	var want := _street_y(probe_poly if probe_poly != null else poly, probe)
	r.check(
		"Auto %s: bleibt auf der Fahrbahn" % name,
		worst < 0.6 and absf(at_probe - want) < 0.6,
		"Abweichung max %.2f m, bei der Probe %.2f / %.2f" % [worst, at_probe, want]
	)


## Height difference of [param y] to the nearest street surface at [param p] (any line).
static func _off_road(plan: StreetPlanData, p: Vector2, y: float) -> float:
	var best := INF
	for poly: StreetPlanData.Poly in plan.roads:
		var near := 99.0
		for i: int in poly.points.size() - 1:
			var a := Vector2(poly.points[i].x, poly.points[i].z)
			var b := Vector2(poly.points[i + 1].x, poly.points[i + 1].z)
			near = minf(near, Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p))
		if near < 1.5:
			best = minf(best, absf(y - _street_y(poly, p)))
	return best


static func _street_y(poly: StreetPlanData.Poly, p: Vector2) -> float:
	var best := INF
	var y := 0.0
	for i: int in poly.points.size() - 1:
		var a := poly.points[i]
		var b := poly.points[i + 1]
		var a2 := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - a2
		var t := clampf((p - a2).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var dd := p.distance_to(a2 + ab * t)
		if dd < best:
			best = dd
			y = lerpf(a.y, b.y, t)
	return y


## Play mode: the player car drives into the tunnel; picture from inside.
func _player_car() -> void:
	var ready: Object = r.bm.get("b6")
	ready.call("_on_play")
	await r.frames(60)
	var drive: Node = r.tree.current_scene.get_node_or_null("DriveController")
	var car: Variant = drive.get("car") if drive != null else null
	if car == null:
		r.check("Spielmodus mit Spielerauto", false)
		r.bm.call("enter_build")
		return
	car.call("place", Vector2(100, -300), PI * 0.5)
	for i: int in 240:
		car.call("drive", 1.0 / 60.0, 1.0, 0.0, false)
		await r.tree.process_frame
	var pos: Vector3 = car.get("position")
	var plan: StreetPlanData = r.roads.editor.plan
	var want := _street_y(P2Checks.poly_at(plan, Vector2(100, -300)), Vector2(pos.x, pos.z))
	r.check(
		"Spielerauto im Tunnel",
		absf(pos.y - want) < 0.8,
		"x=%.0f y=%.1f Straße %.1f" % [pos.x, pos.y, want]
	)
	await r.shot("tunnel_fahrt")
	r.bm.call("enter_build")
	await r.frames(30)
