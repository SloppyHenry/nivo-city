extends "res://tests/test_case.gd"
## E4 S3.3: Fahrspuren, Abbiegewege, Routen und Fahrer auf dem neuen Graphen.

static var _net: LaneNet = null


func _lanes() -> LaneNet:
	if _net == null:
		var graph := TestRealCity.graph()
		var layout := GraphTrafficLayout.build(graph, TestRealCity.plan())
		_net = LaneNet.build(graph, TestRealCity.plan(), layout)
	return _net


## S3.3a: Spuren nur auf Autoklassen, rechts der Kantenmitte, Tempo je Klasse.
func test_lanes_right_of_center() -> void:
	var net := _lanes()
	var graph := TestRealCity.graph()
	assert_true(net.lane_indices().size() > 300, "Zu wenige Spuren.")
	for i: int in net.lane_indices():
		var p := net.pieces[i]
		var e := graph.edges[p.edge]
		assert_true(LaneNet.CAR_CLASSES.has(e.cls), "Spur auf Klasse %d" % e.cls)
		assert_eq(p.speed, LaneNet.SPEED[e.cls])
		var mid := net.point_at(i, p.length * 0.5)
		var head := net.heading_at(i, p.length * 0.5)
		var on := StreetGraph.closest_point_on_polyline(Vector2(mid.x, mid.z), e.points)
		var rel := Vector2(mid.x, mid.z) - (on[0] as Vector2)
		var right := Vector2(-head.y, head.x)
		assert_true(rel.dot(right) > 0.5, "Spur %d nicht rechts" % i)


## S3.3b: jede Spur führt weiter, jeder Abbiegeweg endet auf einer Spur.
func test_every_lane_continues() -> void:
	var net := _lanes()
	for i: int in net.pieces.size():
		var p := net.pieces[i]
		assert_false(p.next.is_empty(), "Stück %d ohne Nachfolger" % i)
		if p.kind == LaneNet.Kind.LINK:
			assert_eq(net.pieces[p.next[0]].kind, LaneNet.Kind.LANE)
			var a: Vector3 = p.points[p.points.size() - 1]
			assert_true(a.distance_to(net.pieces[p.next[0]].points[0]) < 0.01)


## S3.3c: Von fast jeder Spur ist ein Ziel erreichbar (das Netz ist verbunden).
func test_router_reaches_goals() -> void:
	var net := _lanes()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var router := LaneRouter.create(net, rng)
	var dist := router.distances(router.goals[0])
	var lanes := net.lane_indices()
	var reach := 0
	for i: int in lanes:
		reach += 0 if is_inf(dist[i]) else 1
	assert_true(
		reach > lanes.size() * 0.9, "Nur %d/%d Spuren erreichen das Ziel" % [reach, lanes.size()]
	)


## Abbiegewinkel: positiv heißt rechts (Rechtsverkehr-Spurwahl).
func test_turn_angle_sign() -> void:
	assert_true(Vector2(1, 0).angle_to(Vector2(0, 1)) > 0.0)
	assert_true(TrafficLayout.right_of(Vector3(1, 0, 0)).z > 0.0)


## Kurzer Dauerlauf: 30 Autos, 40 s, kein Notsprung, alle kommen voran.
## Prüft die GDScript-Fahrer ([LaneDriver]); Rust rechnet sie im Referenzlauf nach.
func test_short_soak() -> void:
	LaneSim.enabled = false
	var net := _lanes()
	var controller := TrafficLightController.new()
	controller.setup_layout(GraphTrafficLayout.build(TestRealCity.graph(), TestRealCity.plan()))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var router := LaneRouter.create(net, rng)
	var traffic := VehicleTraffic.new()
	traffic.spawn_lanes(30, router, controller, rng)
	for _k: int in 1200:
		controller.tick(1.0 / 30.0)
		traffic.step(1.0 / 30.0)
	var done := 0
	for v: Vehicle in traffic.vehicles:
		var d := v.driver as LaneDriver
		assert_eq(d.respawns, 0, "Notsprung bei Auto %d" % d.id)
		done += d.pieces_done
	assert_true(done > 30 * 3, "Zu wenig Fortschritt: %d" % done)
	traffic.free()
	controller.free()
	LaneSim.enabled = true
