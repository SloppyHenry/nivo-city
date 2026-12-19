extends "res://tests/test_case.gd"
## Tests for CitizenRecycler: far sleeping people come into the ring around the player.

const COUNT := 80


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


func test_brings_people_up_to_the_budget() -> void:
	var setup := _busy_city(14.0)
	var s: CitizenSpawner = setup[0]
	if s == null:
		return  # without the Rust library there is nothing to recycle
	var at: Vector2 = setup[1]
	var want := _want(s, at)
	var before := _active(s, at)
	var rec := CitizenRecycler.new()
	var moved := 0
	for _i: int in 20:
		moved += rec.process(s, s.get(&"_graph"), Vector3(at.x, 20.0, at.y), CitizenRecycler.EVERY)
	var after := _active(s, at)
	assert_true(moved > 0, "Leute umgesetzt")
	assert_true(after > before, "mehr Leute nah: %d -> %d" % [before, after])
	# Reached within the recycler's own leeway (as in the night test below).
	var leeway := maxi(CitizenRecycler.SLACK_MIN, roundi(want * CitizenRecycler.SLACK))
	assert_true(after >= want - leeway - 1, "Budget %d, da %d" % [want, after])
	for c: Citizen in s.citizens:
		if c.leader != null:
			var lp := Vector2(c.leader.position.x, c.leader.position.z)
			assert_true(Vector2(c.position.x, c.position.z).distance_to(lp) < 3.0, "Gruppe mit")
	_free(setup)


func test_parks_people_beyond_the_budget_at_night() -> void:
	var setup := _busy_city(3.0)
	var s: CitizenSpawner = setup[0]
	if s == null:
		return
	var at: Vector2 = setup[1]
	var graph: SidewalkGraph = s.get(&"_graph")
	var ring := CitizenRecycler.ring_nodes(graph, at)
	for i: int in s.citizens.size():
		s.crowd.call(&"relocate", i, ring[i % ring.size()])
	for i: int in s.citizens.size():
		NativeCrowd.advance_one(s, i, 0.0)  # the nodes learn the new places
	var before := _active(s, at)
	var rec := CitizenRecycler.new()
	var parked := 0
	for _i: int in 20:
		parked -= rec.process(s, graph, Vector3(at.x, 20.0, at.y), CitizenRecycler.EVERY)
	var flags: PackedByteArray = s.crowd.call(&"parked")
	assert_true(parked > 0 and flags.count(1) > 0, "Leute geparkt")
	assert_true(_active(s, at) < before, "weniger unterwegs: %d -> %d" % [before, _active(s, at)])
	var want := _want(s, at)
	var leeway := maxi(CitizenRecycler.SLACK_MIN, roundi(want * CitizenRecycler.SLACK))
	assert_true(_active(s, at) <= want + leeway + 3, "nah am Budget %d" % want)
	_free(setup)


func test_sight_blockers_hide_behind_a_building() -> void:
	var sight := SightBlockers.new()
	sight.add(
		PackedVector2Array([Vector2(10, -5), Vector2(20, -5), Vector2(20, 5), Vector2(10, 5)])
	)
	assert_true(sight.blocked(Vector2.ZERO, Vector2(30, 0)), "Haus dazwischen")
	assert_false(sight.blocked(Vector2.ZERO, Vector2(30, 20)), "freie Sicht")
	assert_false(sight.blocked(Vector2(15, 0), Vector2(30, 0)), "Kamera im Haus")


## Spawner with the real buildings at [param hours] and the busiest of a few sidewalk nodes.
func _busy_city(hours: float) -> Array:
	var graph := TestRealCity.walks().graph
	var controller := TestRealCity.controller()
	var none: Array[StreetFurniturePlanner.FurnitureSpec] = []
	var places := CityPlaces.collect(TestRealCity.placements(), none)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var s := CitizenSpawner.new()
	s.place_models = places[0]
	s.place_data = places[1]
	var root := Node.new()
	root.add_child(s)
	s.spawn(COUNT, graph, controller, rng)
	if s.crowd == null:
		root.free()
		controller.free()
		return [null, Vector2.ZERO, root, controller]
	s.crowd.call(&"set_hours", hours)
	var best := graph.nodes[0]
	var top := -1
	for k: int in 12:
		var p := graph.nodes[k * graph.nodes.size() / 12]
		var b: Vector2i = s.crowd.call(&"budget", p, CitizenRecycler.KEEP_M)
		if b.x > top:
			top = b.x
			best = p
	return [s, best, root, controller]


func _want(s: CitizenSpawner, at: Vector2) -> int:
	var b: Vector2i = s.crowd.call(&"budget", at, CitizenRecycler.KEEP_M)
	return roundi(b.x * minf(1.0, s.citizens.size() / float(CitizenRecycler.BUDGET_PEOPLE)))


func _active(s: CitizenSpawner, at: Vector2) -> int:
	var b: Vector2i = s.crowd.call(&"budget", at, CitizenRecycler.KEEP_M)
	return b.y


func _free(setup: Array) -> void:
	(setup[2] as Node).free()
	(setup[3] as Node).free()
