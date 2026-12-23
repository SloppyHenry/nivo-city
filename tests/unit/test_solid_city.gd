extends "res://tests/test_case.gd"
## Solid things in the whole city (Neontal, as on the server): lanes are free of them, and
## nobody is locked in at doors, stops, on sidewalks or when getting out of a car.

const MAX_STEPS := 400
const HALF := Vector2(0.95, 2.05)
## Share of places that may be shut (a door behind a tree is a matter of planning).
const FEW := 0.01

static var _city: ServerCity = null


func before_each() -> void:
	if _city != null:
		return
	_city = ServerCity.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_city)
	_city.build(MapSource.NEONTAL_DIR, func() -> float: return 12.0)
	for i: int in MAX_STEPS:
		if _city.life.pending_units() == 0:
			break
		_city.life.finish_step()


func _solids() -> SolidWorld:
	return _city.life.solids


func test_city_has_every_kind() -> void:
	if _solids() == null:
		return
	var life := _city.life
	var t := Time.get_ticks_usec()
	CitySolids.refresh(life, null)
	print("    %d Teile in %.1f ms" % [_solids().count(), (Time.get_ticks_usec() - t) / 1000.0])
	for p: Vector3 in SolidWorld.poles(life.lamps.layout):
		_shut(p, "Laterne")
	var lights := life.traffic_layout
	for k: int in lights.vehicle_count():
		var at := TrafficLightAssets.glb_placement(
			lights.vehicle_positions[k], -lights.vehicle_dirs[k]
		)
		_shut(at * SolidShapes.middle("strasse/ampel"), "Ampel")
	for p: GlbPlacement in _city.kit:
		if p.group == "baeume":
			_shut(p.transform.origin, "Baum " + p.model)
	var lone := SolidWorld.create()
	StreetSolids.add_all(lone, life.solid_source[0], life.solid_source[1])
	assert_true(lone.count() > 0, "Geländer und Tunnelwände: %d" % lone.count())


func _shut(p: Vector3, what: String) -> void:
	var at := Vector2(p.x, p.z)
	assert_false(_solids().is_open(at, p.y), "%s bei %s blockiert" % [what, at])


func test_lanes_are_free() -> void:
	if _solids() == null:
		return
	var net := _city.life.router.net
	var bad: PackedStringArray = []
	var n := 0
	for i: int in net.lane_indices():
		var s := 0.0
		while s < net.pieces[i].length:
			var p := net.point_at(i, s)
			var d := net.heading_at(i, s)
			n += 1
			if not _solids().bump(Vector3(p.x, p.z, atan2(d.x, d.y)), HALF, p.y).is_empty():
				bad.append("%d@%.0f %s" % [i, s, p.round()])
			s += 3.0
	print("    %d Stellen, %d zu: %s" % [n, bad.size(), ", ".join(bad.slice(0, 12))])
	assert_true(bad.size() <= n * 0.002, "Fahrspuren frei: %d von %d zu" % [bad.size(), n])


func test_sidewalks_are_open() -> void:
	if _solids() == null:
		return
	var g := _city.life.walks.graph
	var bad: PackedStringArray = []
	var n := 0
	for a: int in g.nodes.size():
		for b: int in g.neighbors[a] as Array:
			if b < a:
				continue
			var steps := maxi(1, int(g.nodes[a].distance_to(g.nodes[b]) / 4.0))
			for k: int in steps:
				var t := float(k) / steps
				var at := g.nodes[a].lerp(g.nodes[b], t)
				var y := lerpf(g.heights[a], g.heights[b], t)
				var free := _solids().free_spot(at, y)
				n += 1
				if free.distance_to(at) > 1.6:
					bad.append("%s->%.1f" % [at.round(), free.distance_to(at)])
	print("    %d Stellen, %d zu: %s" % [n, bad.size(), ", ".join(bad.slice(0, 12))])
	assert_true(bad.size() <= n * FEW, "Gehwege frei: %d von %d zu" % [bad.size(), n])


func test_doors_and_stops_are_open() -> void:
	if _solids() == null:
		return
	var bad: PackedStringArray = []
	var n := 0
	for b: GlbPlacement in _city.buildings:
		var key := b.group + "/" + b.model
		for e: Dictionary in BuildingAssets.entrances(key):
			var dir: Vector2 = e["dir"]
			var pos: Vector3 = e["pos"]
			var at := b.transform * (pos + Vector3(dir.x, 0.0, dir.y) * 1.0)
			var q := Vector2(at.x, at.z)
			var free := _solids().free_spot(q, b.transform.origin.y)
			n += 1
			if free.distance_to(q) > 1.3:
				bad.append("%s %s->%.1f" % [b.model, q.round(), free.distance_to(q)])
	for s: StreetFurniturePlanner.FurnitureSpec in _city.life.furniture_plan:
		if s.prop == "bushaltestelle":
			var q := Vector2(s.position.x, s.position.z)
			n += 1
			if _solids().free_spot(q, s.position.y).distance_to(q) > 2.5:
				bad.append("Haltestelle %s" % q.round())
	print("    %d Türen/Haltestellen, %d zu: %s" % [n, bad.size(), ", ".join(bad.slice(0, 12))])
	assert_true(bad.size() <= n * FEW, "Türen frei: %d von %d zu" % [bad.size(), n])


## Getting out everywhere at the kerb: always onto a free place, near the car if possible.
func test_getting_out_never_ends_in_something() -> void:
	if _solids() == null:
		return
	var net := _city.life.router.net
	for i: int in net.lane_indices():
		var p := net.point_at(i, net.pieces[i].length * 0.5)
		var d := net.heading_at(i, net.pieces[i].length * 0.5)
		var pose := Vector3(p.x, p.z, atan2(d.x, d.y))
		var other := Vector3(p.x + d.y * 2.3, p.z - d.x * 2.3, pose.z)
		var boxes := PackedVector3Array([other])
		var out := _solids().exit_spot(pose, HALF, PlayerModeSwitch.EXIT_SIDE, p.y, boxes)
		assert_true(_solids().is_open(out, p.y, boxes), "frei neben %s" % p.round())
		assert_true(out.distance_to(Vector2(p.x, p.z)) < 6.0, "nah am Auto %s" % p.round())


## Costs per call; only printed, the machine may be busy.
func test_cost() -> void:
	if _solids() == null:
		return
	var at := Vector2.ZERO
	for p: Vector3 in SolidWorld.poles(_city.life.lamps.layout).slice(0, 1):
		at = Vector2(p.x + 0.8, p.z)
	var none := PackedVector3Array()
	var t := Time.get_ticks_usec()
	for i: int in 2000:
		_solids().walk(at, at + Vector2(-0.05, 0.0), 0.0, none)
	var walk := (Time.get_ticks_usec() - t) / 2000.0
	t = Time.get_ticks_usec()
	for i: int in 2000:
		_solids().bump(Vector3(at.x, at.y, 0.0), HALF, 0.0)
	print("    walk %.2f µs, bump %.2f µs" % [walk, (Time.get_ticks_usec() - t) / 2000.0])


func test_z_cleanup() -> void:
	MapSource.reset()
	_city.free()
	_city = null
	assert_true(_city == null)


## Every berth of the Neontal map has water, room for the hull and land to step out on.
func test_neontal_berths_are_usable() -> void:
	var map := MapStore.load_map(MapSource.NEONTAL_DIR)
	var solids := _city.life.solids.native()
	var poses := BoatBerths.of(map, solids)
	assert_eq(poses.size(), map.places.size(), "kein Liegeplatz fällt weg")
	assert_true(poses.size() >= 6)
	var probe := BoatPhysics.new()
	probe.use_world(solids)
	for p: Vector3 in poses:
		probe.place(Vector2(p.x, p.y), p.z)
		assert_eq(probe.exit_spot(Vector2(0.35, 0.3)).z, 1.0, "Ausstieg an Land bei %s" % p)
