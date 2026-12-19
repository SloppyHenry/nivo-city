extends "res://tests/test_case.gd"
## Tests rund um citizen (zusammengelegt aus 2 Dateien).

# --- citizen_profiles ----------------------------------------------
# Tests for CitizenProfile and CitizenProfileGenerator.

const SEED_MANY := 42
const SEED_A := 5
const SEED_B := 6
const SEED_PICK := 7
## Number of profiles for the distribution tests.
const CITIZENS := 400
## Number of draws for pick_weighted.
const PICK_TRIES := 50
## Number of hair shapes and lower clothing items.
const HAIR_STYLE_COUNT := 6
const BOTTOM_COUNT := 3
## Spread of dog owners.
const DOG_MIN_SHARE := 0.15
const DOG_MAX_SHARE := 0.35
## Spread of neon hair colors.
const NEON_MIN_SHARE := 0.1
const NEON_MAX_SHARE := 0.3


## 400 profiles with a fixed seed.
func _many() -> Array[CitizenProfile]:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_MANY
	return CitizenProfileGenerator.generate_many(CITIZENS, rng)


## Share of profiles that carry a feature.
func _share(profiles: Array[CitizenProfile], test: Callable) -> float:
	var hits: int = 0
	for profile: CitizenProfile in profiles:
		var is_hit: bool = test.call(profile)
		if is_hit:
			hits += 1
	return float(hits) / float(profiles.size())


## The height and speed bands are kept.
func test_ranges() -> void:
	var height := CitizenProfileGenerator.HEIGHT
	var build := CitizenProfileGenerator.BUILD
	var speed := CitizenProfileGenerator.SPEED
	for p: CitizenProfile in _many():
		assert_true(
			p.height_scale >= height.x and p.height_scale <= height.y,
			"Höhe außerhalb: %f" % p.height_scale
		)
		assert_true(p.build >= build.x and p.build <= build.y, "Breite: %f" % p.build)
		assert_true(
			p.walk_speed >= speed.x and p.walk_speed <= speed.y,
			"Tempo außerhalb: %f" % p.walk_speed
		)


## Gleicher Seed ergibt dieselben Merkmale.
func test_deterministic() -> void:
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = SEED_A
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = SEED_A
	var a: Array[CitizenProfile] = CitizenProfileGenerator.generate_many(CITIZENS, rng_a)
	var b: Array[CitizenProfile] = CitizenProfileGenerator.generate_many(CITIZENS, rng_b)
	assert_almost_eq(a[0].height_scale, b[0].height_scale, 0.0001, "Erste Höhe.")
	assert_eq(a[0].skin_tone, b[0].skin_tone, "Erster Hautton.")
	assert_eq(a[CITIZENS - 1].hair_style, b[CITIZENS - 1].hair_style, "Letzte Frisur.")


## Different seeds give different first heights.
func test_other_seed_differs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_B
	var other: Array[CitizenProfile] = CitizenProfileGenerator.generate_many(CITIZENS, rng)
	var many: Array[CitizenProfile] = _many()
	var diff: float = absf(other[0].height_scale - many[0].height_scale)
	assert_true(diff > 0.0001, "Erste Höhe muss sich unterscheiden.")


## Every presentation, every hairstyle and every bottom appears in 400 profiles.
func test_all_presentations_and_styles_appear() -> void:
	var profiles := _many()
	for index: int in CitizenProfileGenerator.PRESENTATION_COUNT:
		var seen: bool = false
		for p: CitizenProfile in profiles:
			if p.presentation == index:
				seen = true
		assert_true(seen, "Presentation %d fehlt." % index)
	for index: int in HAIR_STYLE_COUNT:
		var seen_style: bool = false
		for p: CitizenProfile in profiles:
			if p.hair_style == index:
				seen_style = true
		assert_true(seen_style, "Frisur %d fehlt." % index)
	for index: int in BOTTOM_COUNT:
		var seen_bottom: bool = false
		for p: CitizenProfile in profiles:
			if p.bottom == index:
				seen_bottom = true
		assert_true(seen_bottom, "Bottom %d fehlt." % index)


## The dog share lies in the expected band.
func test_dog_share() -> void:
	var has_dog := func(p: CitizenProfile) -> bool: return p.has_dog
	var share: float = _share(_many(), has_dog)
	assert_true(share >= DOG_MIN_SHARE and share <= DOG_MAX_SHARE, "Hund-Aanteil %f" % share)


## The share of neon hair colors lies in the band.
func test_neon_hair_share() -> void:
	var is_neon := func(p: CitizenProfile) -> bool:
		return (
			NeonPalette.HAIR_COLORS.find(p.hair_color) >= CitizenProfileGenerator.NATURAL_HAIR_COUNT
		)
	var share: float = _share(_many(), is_neon)
	assert_true(share >= NEON_MIN_SHARE and share <= NEON_MAX_SHARE, "Neon-Aanteil %f" % share)


## A weight of 0 is never drawn, otherwise always the first index.
func test_pick_weighted_respects_zero_sum_fallback() -> void:
	var weights: Array[float] = [1.0, 0.0]
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_PICK
	for _i: int in PICK_TRIES:
		assert_eq(CitizenProfileGenerator.pick_weighted(weights, rng), 0, "Index 0 erwartet.")
	assert_eq(CitizenProfileGenerator.pick_weighted([], rng), 0, "leere Liste.")


# --- citizen_recycler ----------------------------------------------
# Tests for CitizenRecycler: far sleeping people come into the ring around the player.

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
