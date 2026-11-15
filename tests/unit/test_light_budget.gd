extends "res://tests/test_case.gd"
## Tests für LightBudget.bucket_of und LightBudget.bucketed.

## Punkte um den Ursprung, alle weit innerhalb des Eimerfensters.
const NEAR: Array[Vector3] = [
	Vector3(10, 0, 0),
	Vector3(1, 0, 1),
	Vector3(5, 0, 5),
	Vector3(-40, 0, -40),
]


## Der Eimer für den Ursprungspunkt und negative Grenzen.
func test_bucket_of_cells() -> void:
	assert_eq(LightBudget.bucket_of(Vector3(0, 0, 0)), Vector2i(0, 0), "Ursprung in Zelle 0.")
	assert_eq(
		LightBudget.bucket_of(Vector3(31.9, 5, 31.9)), Vector2i(0, 0), "Knapp hinter der Kante."
	)
	assert_eq(
		LightBudget.bucket_of(Vector3(32.0, 0, 32.0)),
		Vector2i(1, 1),
		"Auf der Kante: nächste Zelle."
	)
	assert_eq(
		LightBudget.bucket_of(Vector3(-0.5, 0, -0.5)), Vector2i(-1, -1), "Knapp vor der Kante."
	)


## Die Eimer-Auswahl liefert dieselben Indizes wie nearest(), wenn alles im Fenster liegt.
func test_bucketed_same_as_nearest() -> void:
	for count: int in [2, 3, 4]:
		assert_eq(
			LightBudget.bucketed(NEAR, Vector3.ZERO, count),
			LightBudget.nearest(NEAR, Vector3.ZERO, count),
			"Eimer-Auswahl wie nearest für count %d" % count
		)


## Punkte weit außerhalb des Eimerfensters kommen nicht vor.
func test_bucketed_skips_far_points() -> void:
	var points: Array[Vector3] = NEAR.duplicate()
	points.append(Vector3(400, 0, 400))
	var result: PackedInt32Array = LightBudget.bucketed(points, Vector3.ZERO, 5)
	assert_eq(result.size(), NEAR.size(), "Nur die vier nahen Punkte.")
	for i: int in result:
		assert_true(i != 4, "Der weite Punkt ist nicht dabei.")


## Ist das Budget größer als die Kandidaten, werden alle geliefert.
func test_bucketed_count_larger_than_candidates() -> void:
	var result: PackedInt32Array = LightBudget.bucketed(NEAR, Vector3.ZERO, 9)
	assert_eq(result.size(), NEAR.size(), "Alle Kandidaten.")


## Quelle im Eimer 0 und Quelle im Eimer 2; die Kamera wechselt von einer zur andern.
const SWAP_A: Vector3 = Vector3(0, 0, 0)
const SWAP_B: Vector3 = Vector3(64, 0, 0)
## Schrittweite beim Blenden: drei Schritte ergeben die Blendzeit 0,3 s.
const FADE_STEP: float = 0.1


## Beim Quellenwechsel blendet das Licht stufenweise aus und wieder ein.
## Der Wechsel wird ohne echte Kamera geprüft: [method LightBudget._apply]
## setzt Licht 0 auf Quelle 0, dann steht der Wechsel auf Quelle 1 an.
func test_fade_ramps_energy() -> void:
	var budget := LightBudget.new()
	budget.setup([SWAP_A, SWAP_B], [NeonPalette.WINDOW_WARM, NeonPalette.MOON])
	assert_true(budget.get_children().size() >= 2, "Der Pool hat mindestens zwei Lichter.")
	var light0: OmniLight3D = budget.get_children()[0] as OmniLight3D
	budget._apply(0, 0)
	budget._pending[0] = 1
	budget._process(FADE_STEP)
	assert_true(light0.light_energy > 0.0, "Erster Schritt: noch an.")
	assert_true(light0.light_energy < LightBudget.LIGHT_ENERGY, "Erster Schritt: gedimmt.")
	budget._process(FADE_STEP)
	budget._process(FADE_STEP)
	assert_eq(light0.light_energy, 0.0, "Nach 0,3 s ganz aus.")
	assert_eq(
		light0.position,
		SWAP_B + Vector3.UP * LightBudget.LIGHT_HEIGHT,
		"Erst nach dem Ausblenden auf der neuen Quelle."
	)
	budget._process(FADE_STEP)
	assert_true(light0.light_energy > 0.0, "Rückweg: wieder an.")
	assert_true(light0.light_energy < LightBudget.LIGHT_ENERGY, "Rückweg: noch nicht voll.")
	budget.free()
