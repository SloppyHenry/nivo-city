extends "res://tests/test_case.gd"
## Tests für CitizenProfile und CitizenProfileGenerator.

const SEED_MANY := 42
const SEED_A := 5
const SEED_B := 6
const SEED_PICK := 7
## Anzahl der Profile für die Verteilungs-Tests.
const CITIZENS := 400
## Anzahl der Ziehungen für pick_weighted.
const PICK_TRIES := 50
## Anzahl der Haarformen und der unteren Kleidungsstücke.
const HAIR_STYLE_COUNT := 6
const BOTTOM_COUNT := 3
## Streuung der Hundehaltenden.
const DOG_MIN_SHARE := 0.15
const DOG_MAX_SHARE := 0.35
## Streuung der Neon-Haarfarben.
const NEON_MIN_SHARE := 0.1
const NEON_MAX_SHARE := 0.3


## 400 Profile mit festem Seed.
func _many() -> Array[CitizenProfile]:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_MANY
	return CitizenProfileGenerator.generate_many(CITIZENS, rng)


## Ein Anteil der Profile, die ein Merkmal tragen.
func _share(profiles: Array[CitizenProfile], test: Callable) -> float:
	var hits: int = 0
	for profile: CitizenProfile in profiles:
		var is_hit: bool = test.call(profile)
		if is_hit:
			hits += 1
	return float(hits) / float(profiles.size())


## Die Größen- und Tempo-Bänder werden eingehalten.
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


## Andere Seeds ergeben andere erste Größen.
func test_other_seed_differs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_B
	var other: Array[CitizenProfile] = CitizenProfileGenerator.generate_many(CITIZENS, rng)
	var many: Array[CitizenProfile] = _many()
	var diff: float = absf(other[0].height_scale - many[0].height_scale)
	assert_true(diff > 0.0001, "Erste Höhe muss sich unterscheiden.")


## Jede Presentation, jede Frisur und jedes Bottom taucht in 400 Profilen auf.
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


## Der Hund-Aanteil liegt im erwarteten Band.
func test_dog_share() -> void:
	var has_dog := func(p: CitizenProfile) -> bool: return p.has_dog
	var share: float = _share(_many(), has_dog)
	assert_true(share >= DOG_MIN_SHARE and share <= DOG_MAX_SHARE, "Hund-Aanteil %f" % share)


## Der Anteil der Neon-Haarfarben liegt im Band.
func test_neon_hair_share() -> void:
	var is_neon := func(p: CitizenProfile) -> bool:
		return (
			NeonPalette.HAIR_COLORS.find(p.hair_color) >= CitizenProfileGenerator.NATURAL_HAIR_COUNT
		)
	var share: float = _share(_many(), is_neon)
	assert_true(share >= NEON_MIN_SHARE and share <= NEON_MAX_SHARE, "Neon-Aanteil %f" % share)


## Ein Gewicht von 0 wird nie gezogen, sonst immer der erste Index.
func test_pick_weighted_respects_zero_sum_fallback() -> void:
	var weights: Array[float] = [1.0, 0.0]
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_PICK
	for _i: int in PICK_TRIES:
		assert_eq(CitizenProfileGenerator.pick_weighted(weights, rng), 0, "Index 0 erwartet.")
	assert_eq(CitizenProfileGenerator.pick_weighted([], rng), 0, "leere Liste.")
