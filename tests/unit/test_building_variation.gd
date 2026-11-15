extends "res://tests/test_case.gd"
## Tests fuer die Variation der Bauplaetze: Kran, Tankstelle, Fluegel,
## Turmspitze, Schraedach und Brachflche.

const SEED_A := 1337
const SEED_B := 42
const EPSILON := 0.0001
## Raster von Umland-Grundstuecken (alle ausserhalb des Kerns).
const FAR_ORIGIN := 60.0
## Raster von Kern-Grundstuecken (alle innerhalb des Kerns).
const NEAR_ORIGIN := -36.0
## Seitenlange der Testgrundstuecke.
const LOT_SIZE := 30.0
## Anzahl der Reihen im Raster.
const GRID := 4
## Mindestzahl je Variation, damit alle Formen sicher auftauchen.
const MIN_EACH := 1
## Kran braucht Bauflche, Mast, Ausarm und Gegengewicht.
const CRANE_UNITS := 4
## Tankstelle braucht vier Stuetzen und zwei Inseln.
const GAS_UNITS := 6


## Grundstuecke beider Reviere: der Kern gefuelt, das Umland weit entfernt.
func _lots() -> Array[Rect2]:
	var lots: Array[Rect2] = []
	for row: int in GRID:
		for col: int in GRID:
			var far := Vector2(FAR_ORIGIN + col * LOT_SIZE, FAR_ORIGIN + row * LOT_SIZE)
			lots.append(Rect2(far, Vector2(LOT_SIZE, LOT_SIZE)))
			var near := Vector2(NEAR_ORIGIN + col * LOT_SIZE, NEAR_ORIGIN + row * LOT_SIZE)
			lots.append(Rect2(near, Vector2(LOT_SIZE, LOT_SIZE)))
	return lots


## Bauplaete des Testrasters mit vorgegebenem Seed.
func _plan(seed_value: int) -> Array[BuildingSpec]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return BuildingPlanner.plan(_lots(), rng)


## Zaehlt die Plaete, die ein Pruefer erfuellen.
func _count(specs: Array[BuildingSpec], test: Callable) -> int:
	var n := 0
	for spec: BuildingSpec in specs:
		if test.call(spec):
			n += 1
	return n


## Gleicher Seed ergibt denselben Variation-Plan.
func test_plan_is_deterministic() -> void:
	var a := _plan(SEED_A)
	var b := _plan(SEED_A)
	assert_eq(a.size(), b.size(), "Anzahl der Plaete muss gleich sein.")
	var cranes := _count(a, func(s: BuildingSpec) -> bool: return s.crane)
	assert_eq(cranes, _count(b, func(s: BuildingSpec) -> bool: return s.crane), "Krankranz.")


## Unterschiedliche Seeds fuellen andere Kranzahlen.
func test_different_seed_varies() -> void:
	var a := _count(_plan(SEED_A), func(s: BuildingSpec) -> bool: return s.crane)
	var b := _count(_plan(SEED_B), func(s: BuildingSpec) -> bool: return s.crane)
	assert_true(a != b, "Die Kranzahl muss sich unterscheiden.")


## Alle Varianten erscheinen mindestens einmal.
func test_every_variant_appears() -> void:
	var specs := _plan(SEED_A)
	assert_true(
		_count(specs, func(s: BuildingSpec) -> bool: return s.crane) >= MIN_EACH, "Kein Kran."
	)
	assert_true(
		_count(specs, func(s: BuildingSpec) -> bool: return s.gas) >= MIN_EACH, "Keine Tankstelle."
	)
	assert_true(
		_count(specs, func(s: BuildingSpec) -> bool: return s.wing.size.x > 0.0) >= MIN_EACH,
		"Kein Fluegel."
	)
	assert_true(
		_count(specs, func(s: BuildingSpec) -> bool: return s.has_spire) >= MIN_EACH,
		"Keine Spitze."
	)
	assert_true(
		(
			_count(
				specs,
				func(s: BuildingSpec) -> bool: return s.roof_form == int(BuildingSpec.Roof.GAMBREL)
			)
			>= MIN_EACH
		),
		"Kein Schraedach."
	)
	assert_true(
		(
			_count(
				specs,
				func(s: BuildingSpec) -> bool: return s.roof_form == int(BuildingSpec.Roof.GABLE)
			)
			>= MIN_EACH
		),
		"Kein Sattdach."
	)


## Kran und Tankstelle bleiben in einem ihrer Grundstuecke.
func test_special_sites_inside_lots() -> void:
	var lots := _lots()
	for spec: BuildingSpec in _plan(SEED_A):
		if not spec.crane and not spec.gas:
			continue
		var inside := false
		for lot: Rect2 in lots:
			if lot.grow(EPSILON).encloses(spec.footprint):
				inside = true
		assert_true(inside, "Sonderflche liegt ausserhalb aller Grundstuecke.")


## Der Kran hat seine vier Bauteile und kein Fensterlicht.
func test_crane_has_parts() -> void:
	for spec: BuildingSpec in _plan(SEED_A):
		if not spec.crane:
			continue
		assert_eq(spec.roof_units.size(), CRANE_UNITS, "Kran hat zu wenige Bauteile.")
		assert_eq(spec.window_density, 0.0, "Kran trgt Fensterlicht.")


## Die Tankstelle hat Dachrandlicht, Stuetzen und Inseln.
func test_gas_has_parts() -> void:
	for spec: BuildingSpec in _plan(SEED_A):
		if not spec.gas:
			continue
		assert_true(spec.neon_edge, "Tankstelle ohne Neonrand.")
		assert_eq(spec.roof_units.size(), GAS_UNITS, "Tankstelle hat falsche Bauteilzahl.")


## Der Fluegel liegt in der Grundflche und ist kleiner als der Kerer.
func test_wing_inside_footprint() -> void:
	for spec: BuildingSpec in _plan(SEED_A):
		if spec.wing.size.x <= 0.0:
			continue
		assert_true(
			spec.footprint.grow(EPSILON).encloses(spec.wing), "Fluegel ausserhalb der Grundflche."
		)
		assert_true(spec.wing.size.y < spec.footprint.size.y, "Fluegel so tief wie der Kerer.")


## Die Turmspitze steht im Kern und ersetzt die Antenne.
func test_spire_replaces_antenna() -> void:
	for spec: BuildingSpec in _plan(SEED_A):
		if not spec.has_spire:
			continue
		assert_true(spec.near, "Spitze ausserhalb des Kerns.")
		assert_false(spec.has_antenna, "Spitze und Antenne zugleich.")
		assert_true(spec.spire_height > 0.0, "Spitze ohne Hhe.")


## Dachformen gibt es nur auf flche Umland-Huser ohne Ruecksprung.
func test_roof_forms_only_far() -> void:
	for spec: BuildingSpec in _plan(SEED_A):
		if spec.roof_form == int(BuildingSpec.Roof.FLAT):
			continue
		assert_true(not spec.near, "Dachform im Kern.")
		assert_true(not spec.has_setback, "Dachform auf Ruecksprung.")
		assert_true(spec.roof_depth > 0.0, "Dachform ohne Firsthhhe.")
