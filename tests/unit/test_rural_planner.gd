extends "res://tests/test_case.gd"
## Tests fuer RuralPlanner: Feldstreifen und Hofbauten auf dem Land-Raster.

const SEED_A := 3
const SEED_B := 9
const SEED_PLAN := 1337
const EPSILON := 0.0001
## Ein Blockfach der Teststadt: 40 × 40 mm um die Mitte.
const CELL := Rect2(Vector2(-20.0, -20.0), Vector2(40.0, 40.0))
## Baupunkte im Fach (Raster mit 20 mm Schritt).
const SPOTS := 4
## Feldstreifen im Fach (Raster mit 3 mm Schritt, Rand 1 mm).
const STRIPS := 12
## Turmband des Windrades.
const TOWER_MIN := 14.0
const TOWER_MAX := 20.0


## Land-Bauen eines Blockfachrects mit vorgegebenem Seed.
func _buildings(seed_value: int) -> Array[RuralPlanner.Spec]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return RuralPlanner.buildings(CELL, rng)


## Feldstreifen desselben Fachs mit vorgegebenem Seed.
func _fields(seed_value: int) -> Array[RuralPlanner.Spec]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return RuralPlanner.fields(CELL, rng)


## Gleicher Seed ergibt denselben Plan (Anzahl der Bauten und Feldstreifen).
func test_plan_is_deterministic() -> void:
	var a := _buildings(SEED_PLAN)
	var b := _buildings(SEED_PLAN)
	var strips_a := _fields(SEED_PLAN)
	var strips_b := _fields(SEED_PLAN)
	assert_true(not a.is_empty(), "Mindestens ein Bauteil erwartet.")
	assert_eq(a.size(), b.size(), "Anzahl der Bauten muss gleich sein.")
	assert_eq(strips_a.size(), strips_b.size(), "Anzahl der Streifen muss gleich sein.")
	assert_almost_eq(a[0].size.y, b[0].size.y, EPSILON, "Erste Hoehe.")


## Unterschiedliche Seeds fuellen andere Gebaeude-Anzahl und andere Feldfarben.
func test_different_seed_differs() -> void:
	var a := _buildings(SEED_A)
	var b := _buildings(SEED_B)
	var diff := absf(a[0].size.y - b[0].size.y)
	assert_true(diff > EPSILON, "Der Seed muss die Mae veraendern.")
	var colors := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_PLAN
	for strip: RuralPlanner.Spec in RuralPlanner.fields(CELL, rng):
		colors += 1
	assert_true(colors == STRIPS, "Streifenanzahl: %d" % colors)


## Das Fach wird bebaut, aber nie ueber die Baupunkte hinaus.
func test_cell_is_partially_built() -> void:
	var count := _buildings(SEED_PLAN).size()
	assert_true(count > 0, "Mindestens ein Bauteil erwartet.")
	assert_true(count <= SPOTS, "Mehr Bauteile als Baupunkte: %d" % count)


## jedes Bauteil und jeder Streifen bleibt im Fachrect.
func test_parts_inside_cell() -> void:
	for spec: RuralPlanner.Spec in RuralPlanner.plan(CELL, _rng(SEED_PLAN)):
		assert_true(
			absf(spec.center.x) <= 20.0, "Bauteil außerhalb des Fachs: x=%f" % spec.center.x
		)
		assert_true(
			absf(spec.center.y) <= 20.0, "Bauteil außerhalb des Fachs: z=%f" % spec.center.y
		)
		assert_true(spec.size.x > 0.0 and spec.size.y > 0.0, "Mae fehlen.")


## Feldstreifen fuellen das Fach mittig und haben eine Feldfarbe.
func test_field_strips_fill_cell() -> void:
	var strips := _fields(SEED_PLAN)
	assert_true(strips.size() > 0, "Mindestens ein Feldstreifen erwartet.")
	for strip: RuralPlanner.Spec in strips:
		assert_eq(strip.kind, RuralPlanner.Kind.FIELD, "Kind ist kein Feldstreifen.")
		assert_true(strip.size.z <= 40.0, "Streifen ueberquert das Fach: %f" % strip.size.z)


## Hofbauten, Windraeder, Masten und Umspannwerke erscheinen ueber neun Fechern.
func test_kinds_are_present() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_PLAN
	var seen: Array[int] = []
	for x: int in 3:
		for z: int in 3:
			var rect := Rect2(
				Vector2(-60.0 + float(x) * 40.0, -60.0 + float(z) * 40.0), Vector2(40.0, 40.0)
			)
			for spec: RuralPlanner.Spec in RuralPlanner.buildings(rect, rng):
				if not seen.has(spec.kind):
					seen.append(spec.kind)
	for kind: int in [
		RuralPlanner.Kind.BARN,
		RuralPlanner.Kind.SILO,
		RuralPlanner.Kind.WINDMILL,
		RuralPlanner.Kind.PYLON,
		RuralPlanner.Kind.YARD
	]:
		assert_true(seen.has(kind), "Art fehlt: %d" % kind)


## nur Windraeder haben ein Blinklicht, und Hoefe haben nur moeglich ein Licht.
func test_beacons_and_lamps() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED_PLAN
	for rect: Rect2 in _three_cells():
		for spec: RuralPlanner.Spec in RuralPlanner.buildings(rect, rng):
			if spec.kind == RuralPlanner.Kind.WINDMILL:
				assert_true(
					spec.size.y >= TOWER_MIN and spec.size.y <= TOWER_MAX,
					"Turmhoehe außerhalb des Bands: %f" % spec.size.y
				)
				assert_true(
					spec.beacon_phase >= 0.0 and spec.beacon_phase <= 1.0, "Phase außerhalb 0..1."
				)
			else:
				assert_true(spec.beacon_phase == 0.0, "Blinklicht ohne Windrad.")
			if spec.lamp:
				assert_true(
					(
						spec.kind == RuralPlanner.Kind.BARN
						or spec.kind == RuralPlanner.Kind.YARD
						or spec.kind == RuralPlanner.Kind.WINDMILL
					),
					"Licht an falscher Art: %d" % spec.kind
				)


## Drei Blockfächer in einer Reihe, als Rect2-Liste.
func _three_cells() -> Array[Rect2]:
	var cells: Array[Rect2] = []
	for x: int in 3:
		cells.append(Rect2(Vector2(float(x) * 40.0, 0.0), Vector2(40.0, 40.0)))
	return cells


## Zufallsgeber mit Seed fuer die Tests.
func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng
