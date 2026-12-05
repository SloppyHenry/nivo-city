class_name NativeCrowd
extends RefCounted
## Der Rust-Teil von [CitizenSpawner] ([member CitizenSpawner.crowd]): Gehirne, Überwege
## und Gruppen in [code]CrowdSimNative[/code]. Profile würfelt weiter GDScript mit demselben
## Zufall; dazu wandert sein Stand zwischen GDScript und Rust.

const NATIVE := &"CrowdSimNative"


## Rust-Gegenstück für [param graph] mit den Überwegen von [param traffic]; übernimmt den
## Stand von [param rng]. null ohne Bibliothek.
static func create(
	graph: SidewalkGraph, traffic: TrafficLightController, rng: RandomNumberGenerator
) -> RefCounted:
	if not LaneSim.active() or not ClassDB.class_exists(NATIVE):
		return null
	var neighbors: Array[PackedInt32Array] = []
	for n: Array in graph.neighbors:
		neighbors.append(PackedInt32Array(n))
	var crossings := PackedInt32Array()
	for key: int in graph._crossings:
		var a := key / SidewalkGraph.KEY_BASE
		var b := key % SidewalkGraph.KEY_BASE
		crossings.append_array([a, b, int(graph._crossings[key])])
	var crowd: RefCounted = ClassDB.instantiate(NATIVE)
	var nodes := PackedVector2Array(graph.nodes)
	crowd.call(&"setup", nodes, neighbors, crossings, graph.sidewalk_y)
	var inter := PackedInt32Array()
	var axes := PackedInt32Array()
	var timing := PackedFloat64Array([12.0, 2.5, 2.0, 4.0])
	if traffic != null:
		for cw: Crosswalk in traffic.crosswalks:
			inter.append(cw.intersection)
			axes.append(cw.road_axis)
		var t := traffic.timing
		timing = PackedFloat64Array([t.green, t.yellow, t.all_red, t.pedestrian_flash])
		traffic.crowd = crowd
	crowd.call(&"set_crosswalks", inter, axes, timing)
	crowd.call(&"set_rng_state", rng.state)
	return crowd


## Profil und Startknoten mit [param rng] im Stand von Rust würfeln, Person anlegen.
static func spawn_one(
	s: CitizenSpawner, i: int, graph: SidewalkGraph, rng: RandomNumberGenerator
) -> Citizen:
	rng.state = s.crowd.call(&"rng_state")
	var profile: CitizenProfile = CitizenProfileGenerator.generate(rng)
	var start_node: int = rng.randi_range(0, graph.nodes.size() - 1)
	s.crowd.call(&"set_rng_state", rng.state)
	var citizen := Citizen.new()
	citizen.name = "Citizen%d" % i
	s.add_child(citizen)
	citizen.setup_native(profile, graph, i, start_node, not s.bodiless)
	citizen.native_spawner = s
	s.crowd.call(&"add", i, profile.walk_speed, start_node)
	return citizen


## Gruppen wie [method CitizenSpawner._group], mit dem Zufall im Stand von Rust.
static func group(s: CitizenSpawner, count: int, rng: RandomNumberGenerator) -> void:
	rng.state = s.crowd.call(&"rng_state")
	var plan: Array[int] = GroupPlanner.plan(count, rng)
	s.crowd.call(&"set_rng_state", rng.state)
	var slots: Array[int] = []
	slots.resize(count)
	slots.fill(0)
	for i: int in s.citizens.size():
		var leader_idx: int = plan[i]
		if leader_idx < 0:
			continue
		slots[i] = slots[leader_idx] + 1
		slots[leader_idx] = slots[i]
		s.citizens[i].leader = s.citizens[leader_idx]
		s.citizens[i].slot = slots[i]
		s.citizens[i].profile.walk_speed = s.citizens[leader_idx].profile.walk_speed
		s.crowd.call(&"follow", i, leader_idx, GroupPlanner.offset(slots[i]))
	apply(s, 0.0, true)


## Ein Schritt mit den Stufen von [param s]; danach Lage und Darstellung.
static func step(s: CitizenSpawner, levels: Array[int], delta: float) -> void:
	var lv := PackedByteArray()
	lv.resize(levels.size())
	for i: int in levels.size():
		lv[i] = levels[i]
	var times := PackedFloat64Array()
	if s.lights_controller != null:
		times = s.lights_controller.cycle_times()
	s.crowd.call(&"step", delta, times, lv)
	apply(s, delta, false, levels)


## Überträgt den Stand aller gerechneten Personen ([param all]: aller) auf die Nodes.
static func apply(s: CitizenSpawner, delta: float, all: bool, levels: Array[int] = []) -> void:
	var st: PackedFloat32Array = s.crowd.call(&"state")
	var n: int = ClassDB.class_get_integer_constant(NATIVE, &"STRIDE")
	var animate := not s.headless
	for i: int in s.citizens.size():
		if not all and st[i * n + 9] < 0.5:
			continue
		var lvl := levels[i] if i < levels.size() else ActivityLevel.FULL
		s.citizens[i].apply_native(st, i * n, ActivityLevel.scaled_delta(lvl, delta), animate)


## Nur Person [param i] einen Schritt ([method Citizen.advance] von außen, Tests).
static func advance_one(s: CitizenSpawner, i: int, delta: float) -> void:
	var times := PackedFloat64Array()
	if s.lights_controller != null:
		times = s.lights_controller.cycle_times()
	s.crowd.call(&"advance_one", i, delta, times)
	var st: PackedFloat32Array = s.crowd.call(&"state")
	var n: int = ClassDB.class_get_integer_constant(NATIVE, &"STRIDE")
	s.citizens[i].apply_native(st, i * n, delta, not s.headless)
