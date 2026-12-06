extends "res://tests/test_case.gd"
## Tests for CitizenRecycler: far sleeping people come into the ring around the player.

const COUNT := 80


func _spawn(graph: SidewalkGraph, controller: TrafficLightController) -> CitizenSpawner:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var spawner := CitizenSpawner.new()
	spawner.spawn(COUNT, graph, controller, rng)
	return spawner


func _near(s: CitizenSpawner, at: Vector2, r: float) -> int:
	var n := 0
	for c: Citizen in s.citizens:
		n += int(Vector2(c.position.x, c.position.z).distance_to(at) < r)
	return n


func test_ring_nodes_lie_in_ring() -> void:
	var graph := TestRealCity.walks().graph
	var at := graph.nodes[graph.nodes.size() / 2]
	var ring := CitizenRecycler.ring_nodes(graph, at)
	assert_true(ring.size() > 0, "Gehwegknoten im Ring")
	for i: int in ring:
		var d := graph.nodes[i].distance_to(at)
		assert_true(d >= CitizenRecycler.RING_MIN and d <= CitizenRecycler.RING_MAX)


func test_ring_ahead_when_moving() -> void:
	var graph := TestRealCity.walks().graph
	var at := graph.nodes[graph.nodes.size() / 2]
	var dir := Vector2(1, 0)
	for i: int in CitizenRecycler.ring_nodes(graph, at, dir):
		assert_true((graph.nodes[i] - at).dot(dir) > 0.0, "vor dem Spieler")


func test_brings_people_near_the_player() -> void:
	var graph := TestRealCity.walks().graph
	var controller := TestRealCity.controller()
	var root := Node.new()
	var s := _spawn(graph, controller)
	root.add_child(s)
	if s.crowd == null:
		root.free()
		controller.free()
		return  # without the Rust library there is nothing to recycle
	var at := graph.nodes[graph.nodes.size() / 2]
	var before := _near(s, at, CitizenRecycler.KEEP_M)
	var rec := CitizenRecycler.new()
	var moved := 0
	for _i: int in 20:
		moved += rec.process(s, graph, Vector3(at.x, 20.0, at.y), CitizenRecycler.EVERY)
	var after := _near(s, at, CitizenRecycler.KEEP_M)
	assert_true(moved > 0, "Leute umgesetzt")
	assert_true(after > before, "mehr Leute nah: %d -> %d" % [before, after])
	assert_true(after > COUNT / 2, "die meisten nah: %d" % after)
	for c: Citizen in s.citizens:
		if c.leader != null:
			var lp := Vector2(c.leader.position.x, c.leader.position.z)
			assert_true(Vector2(c.position.x, c.position.z).distance_to(lp) < 3.0, "Gruppe mit")
	root.free()
	controller.free()
