extends "res://tests/test_case.gd"
## The Rust simulation (LaneSimNative) computes lane network, router and random numbers bit for bit like
## the GDScript version (basis for the reference run to match after the rebuild).


func test_rng_matches_godot() -> void:
	if not LaneSim.active():
		print("    (übersprungen: native Bibliothek nicht gebaut)")
		return
	for seed: int in [0, 1, 7, 12345, 987654321]:
		var probe: PackedFloat64Array = ClassDB.class_call_static(
			LaneSim.NATIVE, &"rng_probe", seed, 200
		)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		for k: int in 200:
			assert_eq(probe[k * 3], rng.randf(), "randf seed %d #%d" % [seed, k])
			assert_eq(int(probe[k * 3 + 1]), rng.randi_range(0, 9), "randi seed %d" % seed)
			assert_eq(probe[k * 3 + 2], rng.randf_range(0.85, 1.0), "range seed %d" % seed)


func test_net_and_router_match_gdscript() -> void:
	if not LaneSim.active():
		print("    (übersprungen: native Bibliothek nicht gebaut)")
		return
	var net := TestRealCity.lanes()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var router := LaneRouter.create(net, rng)
	var sim := LaneSim.create(net, router)
	assert_eq(int(sim.call(&"piece_count")), net.pieces.size())
	var bad := 0
	for i: int in net.pieces.size():
		var p := net.pieces[i]
		if float(sim.call(&"piece_length", i)) != p.length:
			bad += 1
		for k: int in 7:
			var s := p.length * float(k) / 5.0 - 0.3
			if sim.call(&"point_at", i, s) != net.point_at(i, s):
				bad += 1
			if sim.call(&"heading_at", i, s) != net.heading_at(i, s):
				bad += 1
	assert_eq(bad, 0, "Längen, Punkte und Richtungen bitgleich")
	var differ := 0
	for goal: int in router.goals.slice(0, 12):
		if sim.call(&"distances", goal) != router.distances(goal):
			differ += 1
	assert_eq(differ, 0, "Restwege je Ziel bitgleich")
