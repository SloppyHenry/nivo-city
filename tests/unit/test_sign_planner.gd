extends "res://tests/test_case.gd"
## Tests für SignPlanner.

const SEED_KINDS := 1337
const SEED_DUAL := 7
## Toleranz für reine Vergleichungen.
const EPSILON := 0.0001
## Höhe eines Buchstabens (wie SignPlanner.LETTER_HEIGHT).
const LETTER := 0.9
## Zwischenraum über/unter den Buchstaben (VERTICAL_PAD).
const V_PAD := 0.3
## Untergrenze der Unterkante hochgestellter Schilder (VERTICAL_BASE.x).
const BASE_MIN := 4.999
## Höhenmitte der Ladenschilder (SHOP_Y).
const SHOP_Y := 3.3
## Anteil der Fassadenlänge, den ein Ladenschild maximal deckt.
const SHOP_FACTOR := 0.7
## Halbe Kantenlänge des Kerngebiets plus Ausladung der Schilder.
const NEAR_BOUND := 46.0 + 15.0


## Schildpläne der Stadt mit vorgegebenem Seed.
func _plan(seed_value: int) -> Array[SignSpec]:
	var net: RoadNetwork = RoadNetwork.build(CityConfig.new())
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var buildings: Array[BuildingSpec] = BuildingPlanner.plan(net.building_lots, rng)
	return SignPlanner.plan(buildings, net.building_lots, rng)


## Es gibt mindestens ein Schild jeder Art.
func test_plan_has_all_kinds() -> void:
	var found_vertical := false
	var found_shop := false
	var found_billboard := false
	for s: SignSpec in _plan(SEED_KINDS):
		if s.kind == SignSpec.Kind.VERTICAL:
			found_vertical = true
		elif s.kind == SignSpec.Kind.SHOP:
			found_shop = true
		elif s.kind == SignSpec.Kind.BILLBOARD:
			found_billboard = true
	assert_true(found_vertical, "Mindestens ein hochgestelltes Schild.")
	assert_true(found_shop, "Mindestens ein Ladenschild.")
	assert_true(found_billboard, "Mindestens eine Werbefläche.")


## Gleicher Seed ergibt denselben Plan (Anzahl, erster und letzter Eintrag).
func test_plan_is_deterministic() -> void:
	var a: Array[SignSpec] = _plan(SEED_DUAL)
	var b: Array[SignSpec] = _plan(SEED_DUAL)
	assert_eq(a.size(), b.size(), "Anzahl der Schilder muss gleich sein.")
	assert_true(not a.is_empty(), "Plan ist leer.")
	var last: int = a.size() - 1
	assert_eq(a[0].text, b[0].text, "Text des ersten Schilds.")
	assert_true(a[0].center.is_equal_approx(b[0].center), "Mitte des ersten Schilds.")
	assert_eq(a[last].text, b[last].text, "Text des letzten Schilds.")
	assert_true(a[last].center.is_equal_approx(b[last].center), "Mitte letzten Schilds.")


## Die Texte stammen aus den vorgegebenen Listen.
func test_texts_from_lists() -> void:
	for s: SignSpec in _plan(SEED_KINDS):
		if s.kind == SignSpec.Kind.VERTICAL:
			assert_true(SignPlanner.VERTICAL_TEXTS.has(s.text), "Vertikaltext: %s" % s.text)
		elif s.kind == SignSpec.Kind.SHOP:
			assert_true(SignPlanner.SHOP_TEXTS.has(s.text), "Shoptext: %s" % s.text)
		elif s.kind == SignSpec.Kind.BILLBOARD:
			assert_true(SignPlanner.BILLBOARD_TEXTS.has(s.text), "Billboardtext: %s" % s.text)


## Die Höhe hochgestellter Schilder folgt den Buchstaben, die Unterkante dem Band.
func test_vertical_height_matches_letters() -> void:
	for s: SignSpec in _plan(SEED_KINDS):
		if s.kind != SignSpec.Kind.VERTICAL:
			continue
		var expected: float = float(s.text.length()) * LETTER + V_PAD
		assert_almost_eq(s.size.y, expected, EPSILON, "Höhe des Schilds.")
		var bottom: float = s.center.y - s.size.y * 0.5
		assert_true(bottom >= BASE_MIN, "Unterkante zu tief: %f" % bottom)


## Ladenschilder bleiben schmaler als die Fassade und liegen auf fester Höhe.
func test_shop_width_limits() -> void:
	for s: SignSpec in _plan(SEED_KINDS):
		if s.kind != SignSpec.Kind.SHOP:
			continue
		var limit: float = s.facade_width * SHOP_FACTOR + EPSILON
		assert_true(s.size.x <= limit, "Breite %f > %f" % [s.size.x, limit])
		assert_almost_eq(s.center.y, SHOP_Y, EPSILON, "Höhe des Ladenschilds.")


## Alle Blickrichtungen sind waagerecht und Einheitsvektoren.
func test_normals_are_horizontal_unit() -> void:
	for s: SignSpec in _plan(SEED_KINDS):
		assert_true(absf(s.normal.y) < EPSILON, "Normal nicht waagerecht.")
		assert_almost_eq(s.normal.length(), 1.0, EPSILON, "Normal nicht 1.")


## Die Schilder stehen ausschließlich im Kerngebiet.
func test_signs_only_near_center() -> void:
	for s: SignSpec in _plan(SEED_KINDS):
		var spread: float = maxf(absf(s.center.x), absf(s.center.z))
		assert_true(spread < NEAR_BOUND, "Schild zu weit draußen: %f" % spread)
