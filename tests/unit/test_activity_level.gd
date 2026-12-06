extends "res://tests/test_case.gd"
## Tests for ActivityLevel: level by distance and update curve.

## Point just below the upper limit of a level in m.
const JUST_UNDER: float = 159.9
## Point just below the upper limit of the coarse level in m.
const JUST_UNDER_MID: float = 359.9
## Frame count that gives one full round of the coarse curve.
const ROUND: int = 8
## Frame time for the fourfold check in seconds.
const STEP: float = 0.25


## The level follows the limits: full below 160, coarse below 360, otherwise sleeping.
func test_level_thresholds() -> void:
	assert_eq(ActivityLevel.level(0.0), ActivityLevel.FULL, "Innen ist voll")
	assert_eq(ActivityLevel.level(JUST_UNDER), ActivityLevel.FULL, "Knapp unter 160 ist voll")
	assert_eq(ActivityLevel.level(ActivityLevel.NEAR_M), ActivityLevel.COARSE, "Bei 160 ist grob")
	assert_eq(ActivityLevel.level(JUST_UNDER_MID), ActivityLevel.COARSE, "Knapp unter 360 ist grob")
	assert_eq(ActivityLevel.level(ActivityLevel.MID_M), ActivityLevel.SLEEP, "Bei 360 schläft es")
	assert_eq(ActivityLevel.level(1000.0), ActivityLevel.SLEEP, "Weit ist schlafend")


## Full levels work every frame, sleeping ones never, coarse ones every 4th frame.
func test_updates_curve() -> void:
	assert_true(ActivityLevel.updates(ActivityLevel.FULL, 3), "Volle arbeitet jeden Frame")
	assert_false(ActivityLevel.updates(ActivityLevel.SLEEP, 0), "Schlafende arbeitet nie")
	for frame: int in ROUND:
		var want: bool = frame % ActivityLevel.COARSE_EVERY == 0
		assert_eq(
			ActivityLevel.updates(ActivityLevel.COARSE, frame), want, "Grobe nur jeder 4. Frame"
		)


## Coarse levels get four times the frame time, the others the normal one.
func test_scaled_delta() -> void:
	assert_almost_eq(
		ActivityLevel.scaled_delta(ActivityLevel.COARSE, STEP),
		STEP * ActivityLevel.COARSE_EVERY,
		0.0001,
		"Grobe Zeit ist vierfach"
	)
	assert_eq(ActivityLevel.scaled_delta(ActivityLevel.FULL, STEP), STEP, "Volle Zeit bleibt")
	assert_eq(ActivityLevel.scaled_delta(ActivityLevel.SLEEP, STEP), STEP, "Schlafende Zeit bleibt")
