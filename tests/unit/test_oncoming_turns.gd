extends "res://tests/test_case.gd"
## Two turning cars that come at each other in a junction: neither of them may wait for good.

## Starts of two left turns of a junction without lights in the real city. Their paths pass
## side by side, but each car has the other one in its look-ahead cone.
const STARTS: Array[Vector2] = [Vector2(-178.0, -9.0), Vector2(-174.0, 9.0)]
const ENDS: Array[Vector2] = [Vector2(-167.0, 2.0), Vector2(-185.0, -2.0)]
## Closer than this (m, centres) the cars would touch.
const TOUCH := 1.9


func test_both_left_turns_get_through() -> void:
	LaneSim.enabled = false
	var graph := TestRealCity.graph()
	var layout := GraphTrafficLayout.build(graph, TestRealCity.plan())
	var net := LaneNet.build(graph, TestRealCity.plan(), layout)
	var pair: Array[int] = [_link(net, 0), _link(net, 1)]
	assert_true(pair[0] >= 0 and pair[1] >= 0, "Abbiegespuren fehlen")
	if pair[0] >= 0 and pair[1] >= 0:
		_drive(net, layout, pair)
	LaneSim.enabled = true


## As in the Rust traffic: oncoming turns at lights are never given at the same time.
func test_oncoming_turns_at_lights_exclude_each_other() -> void:
	var graph := TestRealCity.graph()
	var layout := GraphTrafficLayout.build(graph, TestRealCity.plan())
	var net := LaneNet.build(graph, TestRealCity.plan(), layout)
	var turns := JunctionGateRust.oncoming(net)
	assert_true(not turns.is_empty(), "Keine entgegenkommenden Abbieger")
	for link: int in turns:
		assert_true(net.gate.is_gated(link), "Spur %d ohne Sperre" % link)


func _link(net: LaneNet, which: int) -> int:
	for i: int in net.pieces.size():
		if net.pieces[i].kind != LaneNet.Kind.LINK:
			continue
		var a := net.point_at(i, 0.0)
		var b := net.point_at(i, net.pieces[i].length)
		if (
			Vector2(a.x, a.z).distance_to(STARTS[which]) < 0.5
			and Vector2(b.x, b.z).distance_to(ENDS[which]) < 0.5
		):
			return i
	return -1


func _drive(net: LaneNet, layout: TrafficLayout, pair: Array[int]) -> void:
	var controller := TrafficLightController.new()
	controller.setup_layout(layout)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var router := LaneRouter.create(net, rng)
	var traffic := VehicleTraffic.new()
	var drivers: Array[LaneDriver] = []
	# Both already in the junction, where they had stopped.
	for i: int in 2:
		var d := LaneDriver.new()
		d.setup_lane(router, controller, rng, i, pair[i], 5.6 + 0.8 * i)
		traffic.add_driver(d, Color.WHITE)
		drivers.append(d)
	var closest := INF
	var done := [false, false]
	for _k: int in 600:
		controller.tick(1.0 / 30.0)
		traffic.step(1.0 / 30.0)
		for i: int in 2:
			done[i] = done[i] or drivers[i].piece != pair[i]
		if not done[0] and not done[1]:
			closest = minf(closest, drivers[0].position().distance_to(drivers[1].position()))
		if done[0] and done[1]:
			break
	assert_true(done[0] and done[1], "Beide durch: %s" % [done])
	assert_eq(drivers[0].respawns + drivers[1].respawns, 0, "Kein Notsprung")
	assert_true(closest > TOUCH, "Berührung: %.2f m" % closest)
	traffic.free()
	controller.free()
