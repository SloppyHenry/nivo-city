extends "res://tests/test_case.gd"
## Tests for NeonSigns (pure helper functions).

## Dimmed glow in the flicker window (FLICKER_OFF).
const DIM := 0.25
## Points in time within the end window (CYCLE - WINDOW up to CYCLE).
const TAIL_ON := 4.9
const TAIL_TOGGLE := 4.95
const TAIL_OFF := 5.0
## End of the cycle (FLICKER_CYCLE).
const CYCLE_END := 5.3
## Phase offset that shifts into the end window.
const SHIFT := 4.95
## Tolerance for pure comparisons.
const EPSILON := 0.0001


## Almost the whole cycle glows unchanged.
func test_flicker_on_most_of_cycle() -> void:
	assert_eq(NeonSigns.flicker_level(0.0, 0.0), 1.0, "Start leuchtet.")
	assert_eq(NeonSigns.flicker_level(TAIL_ON, 0.0), 1.0, "Knapp vor dem Fenster.")


## In the end window bright and dimmed phases alternate.
func test_flicker_toggles_at_end() -> void:
	assert_eq(NeonSigns.flicker_level(TAIL_TOGGLE, 0.0), DIM, "Ungerader Index -> gedämpft.")
	assert_eq(NeonSigns.flicker_level(TAIL_OFF, 0.0), 1.0, "Gerader Index -> hell.")
	var found_dim := false
	var found_full := false
	var t := TAIL_TOGGLE
	while t < CYCLE_END:
		var level: float = NeonSigns.flicker_level(t, 0.0)
		if is_equal_approx(level, DIM):
			found_dim = true
		elif is_equal_approx(level, 1.0):
			found_full = true
		t += EPSILON
	assert_true(found_dim, "Keine gedämpfte Phase im Endfenster.")
	assert_true(found_full, "Keine helle Phase im Endfenster.")


## The phase offset shifts the flicker window.
func test_flicker_phase_shifts() -> void:
	assert_almost_eq(NeonSigns.flicker_level(0.0, SHIFT), DIM, EPSILON, "Phase 4.95.")


## The sign basis points with +Z in the facing direction of the lettering.
func test_sign_basis_faces_normal() -> void:
	for n: Vector3 in [Vector3(1, 0, 0), Vector3(0, 0, -1)]:
		assert_true(
			NeonSigns.sign_basis(n).z.is_equal_approx(n), "Achse z folgt der Normalen %s" % str(n)
		)
