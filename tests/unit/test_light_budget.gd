extends "res://tests/test_case.gd"
## Tests for LightBudget.bucket_of and LightBudget.bucketed.

## Points around the origin, all well inside the bucket window.
const NEAR: Array[Vector3] = [
	Vector3(10, 0, 0),
	Vector3(1, 0, 1),
	Vector3(5, 0, 5),
	Vector3(-40, 0, -40),
]


## The bucket for the origin point and negative bounds.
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


## The bucket selection returns the same indices as nearest() when everything is in the window.
func test_bucketed_same_as_nearest() -> void:
	for count: int in [2, 3, 4]:
		assert_eq(
			LightBudget.bucketed(NEAR, Vector3.ZERO, count),
			LightBudget.nearest(NEAR, Vector3.ZERO, count),
			"Eimer-Auswahl wie nearest für count %d" % count
		)


## Points far outside the bucket window don't show up.
func test_bucketed_skips_far_points() -> void:
	var points: Array[Vector3] = NEAR.duplicate()
	points.append(Vector3(400, 0, 400))
	var result: PackedInt32Array = LightBudget.bucketed(points, Vector3.ZERO, 5)
	assert_eq(result.size(), NEAR.size(), "Nur die vier nahen Punkte.")
	for i: int in result:
		assert_true(i != 4, "Der weite Punkt ist nicht dabei.")


## If the budget is larger than the candidates, all are returned.
func test_bucketed_count_larger_than_candidates() -> void:
	var result: PackedInt32Array = LightBudget.bucketed(NEAR, Vector3.ZERO, 9)
	assert_eq(result.size(), NEAR.size(), "Alle Kandidaten.")


## Source in bucket 0 and source in bucket 2; the camera moves from one to the other.
const SWAP_A: Vector3 = Vector3(0, 0, 0)
const SWAP_B: Vector3 = Vector3(64, 0, 0)
## Step size when blending: three steps give the blend time 0.3 s.
const FADE_STEP: float = 0.1


## When the source changes, the light fades out and back in step by step.
## The change is tested without a real camera: [method LightBudget._apply]
## puts light 0 on source 0, then the change to source 1 is pending.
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


## A light that already shines on a wanted source keeps it, only the rest is handed out anew.
func test_kept_lights_do_not_change_places() -> void:
	var now: Array[int] = [7, 3, 5]
	assert_eq(LightBudget.kept(PackedInt32Array([3, 9, 7]), now), PackedInt32Array([7, 3, 9]))


## Signs shine at their own place, weaker in reach than a lamp; later lamps stay lamps.
func test_signs_are_told_from_lamps() -> void:
	var budget := LightBudget.new()
	budget.setup([SWAP_A], [NeonPalette.WINDOW_WARM])
	budget.add_signs([SWAP_B], [NeonPalette.MOON])
	budget.add_sources([SWAP_A], [NeonPalette.WINDOW_WARM])
	var light := budget.get_children()[0] as OmniLight3D
	budget._apply(0, 1)
	assert_eq(light.position, SWAP_B, "sign light not at its place")
	assert_eq(light.omni_range, LightBudget.SIGN_RANGE)
	budget._process(1.0)
	assert_almost_eq(light.light_energy, LightBudget.SIGN_ENERGY, 0.001)
	for lamp: int in [0, 2]:
		budget._apply(0, lamp)
		assert_eq(light.omni_range, LightBudget.LIGHT_RANGE, "lamp %d" % lamp)
	budget.free()
