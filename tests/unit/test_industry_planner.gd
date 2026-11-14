extends "res://tests/test_case.gd"
## Tests für IndustryPlanner: Industrie-Bauteile auf dem groben Raster.

const SEED_A := 3
const SEED_B := 9
const SEED_PLAN := 1337
const EPSILON := 0.0001
## Ein Blockfach der Teststadt: 40 × 40 mm um die Mitte.
const CELL := Rect2(Vector2(-20.0, -20.0), Vector2(40.0, 40.0))
## Höhenband des Schlots.
const STACK_MIN := 9.0
const STACK_MAX := 15.0
## Baupunkte im Fach (Raster mit 20 mm Schritt).
const SPOTS := 4


## Bauplan eines Blockfachrects mit vorgegebenem Seed.
func _plan(seed_value: int) -> Array[IndustryPlanner.Spec]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return IndustryPlanner.plan(CELL, rng)


## Gleicher Seed ergibt denselben Plan (Anzahl und erste Größe).
func test_plan_is_deterministic() -> void:
	var a: Array[IndustryPlanner.Spec] = _plan(SEED_PLAN)
	var b: Array[IndustryPlanner.Spec] = _plan(SEED_PLAN)
	assert_eq(a.size(), b.size(), "Anzahl der Bauteile muss gleich sein.")
	assert_true(not a.is_empty(), "Mindestens ein Bauteil erwartet.")
	assert_almost_eq(a[0].size.y, b[0].size.y, EPSILON, "Erste Höhe.")


## Unterschiedliche Seeds führen zu anderen Größen.
func test_different_seed_differs() -> void:
	var a: Array[IndustryPlanner.Spec] = _plan(SEED_A)
	var b: Array[IndustryPlanner.Spec] = _plan(SEED_B)
	assert_true(not a.is_empty() and not b.is_empty(), "Ein Plan ist leer.")
	var diff := absf(a[0].size.y - b[0].size.y)
	assert_true(diff > EPSILON, "Der Seed muss die Maße verändern.")


## Das Fach wird bebaut, aber nie über die Baupunkte hinaus.
func test_cell_is_partially_built() -> void:
	var count := _plan(SEED_PLAN).size()
	assert_true(count > 0, "Mindestens ein Bauteil erwartet.")
	assert_true(count <= SPOTS, "Mehr Bauteile als Baupunkte: %d" % count)


## Jedes Bauteil bleibt im Fachrect und hat Maße über Null.
func test_parts_inside_cell() -> void:
	for spec: IndustryPlanner.Spec in _plan(SEED_PLAN):
		assert_true(
			absf(spec.center.x) <= 20.0, "Bauteil außerhalb des Fachs: x=%f" % spec.center.x
		)
		assert_true(
			absf(spec.center.y) <= 20.0, "Bauteil außerhalb des Fachs: z=%f" % spec.center.y
		)
		assert_true(spec.size.x > 0.0 and spec.size.y > 0.0, "Maße fehlen.")


## Es gibt mindestens einen Schlot und eine Halle (über neun Fächer verteilt).
func test_kinds_are_present() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_PLAN
	var stacks := 0
	var halls := 0
	for x: int in 3:
		for z: int in 3:
			var rect := Rect2(
				Vector2(-60.0 + float(x) * 40.0, -60.0 + float(z) * 40.0), Vector2(40.0, 40.0)
			)
			for spec: IndustryPlanner.Spec in IndustryPlanner.plan(rect, rng):
				if spec.kind == IndustryPlanner.Kind.STACK:
					stacks += 1
				elif spec.kind == IndustryPlanner.Kind.HALL:
					halls += 1
	assert_true(stacks > 0, "Mindestens ein Schlot erwartet.")
	assert_true(halls > 0, "Mindestens eine Halle erwartet.")


## Schlot-Höhen halten das Band ein und nur Schlote haben Warnlicht.
func test_stack_band_and_beacons() -> void:
	for spec: IndustryPlanner.Spec in _plan(SEED_PLAN):
		if spec.kind == IndustryPlanner.Kind.STACK:
			assert_true(
				spec.size.y >= STACK_MIN and spec.size.y <= STACK_MAX,
				"Schlothöhe außerhalb des Bands: %f" % spec.size.y
			)
			assert_true(
				spec.beacon_phase >= 0.0 and spec.beacon_phase <= 1.0, "Phase außerhalb 0..1."
			)
		else:
			assert_true(spec.beacon_phase == 0.0, "Warnlicht ohne Schlot.")
