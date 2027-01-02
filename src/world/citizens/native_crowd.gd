class_name NativeCrowd
extends RefCounted
## The Rust part of [CitizenSpawner] ([member CitizenSpawner.crowd]): brains, crossings
## and groups in [code]CrowdSimNative[/code]. GDScript still rolls the profiles with the same
## random generator; its state travels between GDScript and Rust for that.

const NATIVE := &"CrowdSimNative"
## Share of the people living a daily routine; the rest are passers-by.
const RESIDENT_SHARE: float = 0.35
## People this far (m) outside the picture still count as seen: their shadows reach into it, and
## they are back in step before they enter it.
const VIEW_MARGIN: float = 8.0
const REST_EVERY: int = 8


## Rust counterpart for [param graph] with the crossings of [param traffic]; takes over the
## state of [param rng]. null without the library.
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
	if crowd.has_method(&"set_walkway"):
		crowd.call(&"set_walkway", graph.heights, graph.room)
		crowd.call(&"set_roads", graph.roads)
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


## Roll profile and start node with [param rng] at Rust's state, create the person.
static func spawn_one(
	s: CitizenSpawner, i: int, graph: SidewalkGraph, rng: RandomNumberGenerator
) -> Citizen:
	rng.state = s.crowd.call(&"rng_state")
	var profile: CitizenProfile = CitizenProfileGenerator.generate(rng)
	s.crowd.call(&"set_rng_state", rng.state)
	# Busy sidewalks (buildings, shops, places) much more likely than bare road.
	var start_node: int = s.crowd.call(&"spawn_node")
	if start_node < 0:
		start_node = rng.randi_range(0, graph.nodes.size() - 1)
	var citizen := Citizen.new()
	citizen.name = "Citizen%d" % i
	s.add_child(citizen)
	citizen.setup_native(profile, graph, i, start_node, not s.bodiless)
	citizen.native_spawner = s
	s.crowd.call(&"add", i, profile.walk_speed, start_node)
	s.crowd.call(&"set_dog", i, profile.has_dog)
	if s.crowd.has_method(&"set_umbrella"):
		s.crowd.call(&"set_umbrella", i, V2CitizenBody.opens_at(profile))
	return citizen


## Groups are planned in Rust ([code]form_groups[/code]); here only the display learns
## who walks with whom.
static func group(s: CitizenSpawner, count: int, _rng: RandomNumberGenerator) -> void:
	var plan: PackedInt32Array = s.crowd.call(&"form_groups", count)
	var slots: Array[int] = []
	slots.resize(plan.size())
	slots.fill(0)
	for i: int in mini(plan.size(), s.citizens.size()):
		var leader_idx: int = plan[i]
		if leader_idx < 0:
			continue
		slots[leader_idx] += 1
		slots[i] = slots[leader_idx]
		s.citizens[i].leader = s.citizens[leader_idx]
		s.citizens[i].slot = slots[i]
		s.citizens[i].profile.walk_speed = s.citizens[leader_idx].profile.walk_speed
	# Part of the people get a home, a job and a day plan (Rust, crowd_routine).
	if s.crowd.has_method(&"make_residents"):
		s.crowd.call(&"make_residents", RESIDENT_SHARE)
	apply(s, 0.0, true)


## One step with the levels of [param s]; then position and display.
static func step(s: CitizenSpawner, levels: Array[int], delta: float) -> void:
	var lv := PackedByteArray()
	lv.resize(levels.size())
	for i: int in levels.size():
		lv[i] = levels[i]
	var times := PackedFloat64Array()
	if s.lights_controller != null:
		times = s.lights_controller.cycle_times()
	_send_bumpers(s, delta)
	_send_water(s)
	s.crowd.call(&"step", delta, times, lv)
	apply(s, delta, false, levels)


## The water people fall into, whenever the lookup is a new one, and the stairs out of it.
static func _send_water(s: CitizenSpawner) -> void:
	if not s.crowd.has_method(&"set_water"):
		return
	var water := WaterQuery.native()
	var id := 0 if water == null else water.get_instance_id()
	if int(s.get_meta(&"water_id", -1)) != id:
		s.set_meta(&"water_id", id)
		s.crowd.call(&"set_water", water)
	var ways := WaterQuery.ways_out()
	if s.get_meta(&"water_ways", PackedVector3Array()) != ways:
		s.set_meta(&"water_ways", ways)
		s.crowd.call(&"set_exits", ways)


## The player on foot ([member CitizenSpawner.bumper]) with the velocity since the last step.
static func _send_bumpers(s: CitizenSpawner, delta: float) -> void:
	var pos := PackedVector2Array()
	var vel := PackedVector2Array()
	if s.bumper != null and is_instance_valid(s.bumper) and delta > 0.0:
		var at := Vector2(s.bumper.global_position.x, s.bumper.global_position.z)
		var last: Vector2 = s.bumper.get_meta(&"crowd_last", at)
		s.bumper.set_meta(&"crowd_last", at)
		pos.append(at)
		vel.append((at - last) / delta)
	s.crowd.call(&"set_bumpers", pos, vel)


## Transfers the state of all computed people ([param all]: all) to the nodes. Whoever is out
## of the picture moves on, but animates only every [constant REST_EVERY]th frame.
static func apply(s: CitizenSpawner, delta: float, all: bool, levels: Array[int] = []) -> void:
	var st: PackedFloat32Array = s.crowd.call(&"state")
	var n: int = ClassDB.class_get_integer_constant(NATIVE, &"STRIDE")
	var animate := not s.headless
	var seen := PackedByteArray() if all else _in_view(s)
	for i: int in s.citizens.size():
		if not all and st[i * n + 9] < 0.5:
			continue
		var lvl := levels[i] if i < levels.size() else ActivityLevel.FULL
		var rests := lvl == ActivityLevel.FULL and i < seen.size() and seen[i] == 0
		if rests and (i + s._frame) % REST_EVERY != 0:
			s.citizens[i].move_native(st, i * n)
			continue
		var frames := float(REST_EVERY) if rests else 1.0
		var time := ActivityLevel.scaled_delta(lvl, delta) * frames
		s.citizens[i].apply_native(st, i * n, time, animate, frames)
		if animate:
			s.citizens[i].rest(rests)


## Per person: 1 if the camera sees them or nearly does; empty without a camera.
static func _in_view(s: CitizenSpawner) -> PackedByteArray:
	var cam := s._camera() if s.is_inside_tree() else null
	if cam == null or not s.crowd.has_method(&"in_view"):
		return PackedByteArray()
	return s.crowd.call(&"in_view", cam.get_frustum(), VIEW_MARGIN)


## Only person [param i] takes a step ([method Citizen.advance] from outside, tests).
static func advance_one(s: CitizenSpawner, i: int, delta: float) -> void:
	var times := PackedFloat64Array()
	if s.lights_controller != null:
		times = s.lights_controller.cycle_times()
	s.crowd.call(&"advance_one", i, delta, times)
	var st: PackedFloat32Array = s.crowd.call(&"state")
	var n: int = ClassDB.class_get_integer_constant(NATIVE, &"STRIDE")
	s.citizens[i].apply_native(st, i * n, delta, not s.headless)


## Time of day for the crowd sim (shops by day, pubs at night), from the light clock;
## without a clock (menu, tests) the start time of a game.
static func send_hours(s: CitizenSpawner) -> void:
	if s.crowd == null:
		return
	var seconds := 0.0
	if s.clock.is_valid():
		seconds = s.clock.call()
	elif s.lights_controller != null and s.lights_controller.clock.is_valid():
		seconds = s.lights_controller.clock.call()
	s.crowd.call(&"set_hours", SaveGame.clock_hours(seconds, GameClock.current_day))
