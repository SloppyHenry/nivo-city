extends "res://tests/test_case.gd"
## Tests für SuburbPlanner: Vorstadt-Häuser auf dem feinen Raster.

const SEED_A := 7
const SEED_B := 21
const SEED_PLAN := 1337
const EPSILON := 0.0001
## Ein Blockfach der Teststadt: 40 × 40 mm um die Mitte.
const CELL := Rect2(Vector2(-20.0, -20.0), Vector2(40.0, 40.0))
## Höhenband der Vorstadt-Häuser.
const HEIGHT_MIN := 3.5
const HEIGHT_MAX := 7.0
## Anzahl der Baupunkte im Fach (Raster mit 12 mm Schritt).
const SPOTS := 9


## Bauplan eines Blockfachrects mit vorgegebenem Seed.
func _plan(seed_value: int) -> Array[BuildingSpec]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return SuburbPlanner.plan(CELL, rng)


## Gleicher Seed ergibt denselben Plan (Anzahl und erste Höhe).
func test_plan_is_deterministic() -> void:
	var a: Array[BuildingSpec] = _plan(SEED_PLAN)
	var b: Array[BuildingSpec] = _plan(SEED_PLAN)
	assert_eq(a.size(), b.size(), "Anzahl der Häuser muss gleich sein.")
	assert_true(not a.is_empty(), "Mindestens ein Haus erwartet.")
	assert_almost_eq(a[0].height, b[0].height, EPSILON, "Erste Höhe.")


## Unterschiedliche Seeds führen zu anderen Höhen.
func test_different_seed_differs() -> void:
	var a: Array[BuildingSpec] = _plan(SEED_A)
	var b: Array[BuildingSpec] = _plan(SEED_B)
	assert_true(not a.is_empty() and not b.is_empty(), "Ein Plan ist leer.")
	var diff := absf(a[0].height - b[0].height) + absf(a[0].roof_depth - b[0].roof_depth)
	assert_true(diff > EPSILON, "Der Seed muss die Hausmaße verändern.")


## Das Fach wird bebaut, aber nicht vollständig gefüllt.
func test_cell_is_partially_built() -> void:
	var count := _plan(SEED_PLAN).size()
	assert_true(count > 0, "Mindestens ein Haus erwartet.")
	assert_true(count < SPOTS, "Der Zufall lässt Baupunkte frei: %d" % count)


## Jedes Haus bleibt im Fachrect und im Grundstücksrect.
func test_houses_stay_inside_cell_and_lot() -> void:
	for spec: BuildingSpec in _plan(SEED_PLAN):
		assert_true(CELL.grow(EPSILON).encloses(spec.footprint), "Haus außerhalb des Fachs.")
		assert_true(spec.lot.encloses(spec.footprint), "Haus außerhalb des Grundstücks.")


## Die Höhen halten das vorgegebene Band ein.
func test_heights_in_band() -> void:
	for spec: BuildingSpec in _plan(SEED_PLAN):
		assert_true(
			spec.height >= HEIGHT_MIN and spec.height <= HEIGHT_MAX,
			"Höhe außerhalb des Bands: %f" % spec.height
		)


## Jedes Haus bekommt ein Sattdach mit First in z-Richtung.
func test_roof_is_gable() -> void:
	for spec: BuildingSpec in _plan(SEED_PLAN):
		assert_eq(spec.roof_form, BuildingSpec.Roof.GABLE, "Kein Sattdach geplant.")
		assert_false(spec.roof_ridge_x, "Der First läuft in z-Richtung.")
		assert_true(spec.roof_depth > 0.0, "Die Firsthöhe fehlt.")


## Der Körper bleibt kleiner als das Grundstück (Hof und Garten).
func test_footprint_smaller_than_lot() -> void:
	for spec: BuildingSpec in _plan(SEED_PLAN):
		assert_true(spec.lot.size.x > spec.footprint.size.x, "Kein seitlicher Hof.")
		assert_true(spec.lot.size.y > spec.footprint.size.y, "Kein Gartenstreifen.")
