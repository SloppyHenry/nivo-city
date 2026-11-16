extends "res://tests/test_case.gd"
## Tests für ActivityLevel: Stufe nach Entfernung und Update-Kurve.

## Punkt knapp unter der Obergrenze einer Stufe in m.
const JUST_UNDER: float = 159.9
## Punkt knapp unter der Obergrenze der groben Stufe in m.
const JUST_UNDER_MID: float = 359.9
## Framezahl, die eine volle Durchrunde der groben Kurve ergibt.
const ROUND: int = 8
## Framezeit für die Vierfach-Probe in Sekunden.
const STEP: float = 0.25


## Die Stufe folgt den Grenzen: voll unter 160, grob unter 360, sonst schlafend.
func test_level_thresholds() -> void:
	assert_eq(ActivityLevel.level(0.0), ActivityLevel.FULL, "Innen ist voll")
	assert_eq(ActivityLevel.level(JUST_UNDER), ActivityLevel.FULL, "Knapp unter 160 ist voll")
	assert_eq(ActivityLevel.level(ActivityLevel.NEAR_M), ActivityLevel.COARSE, "Bei 160 ist grob")
	assert_eq(ActivityLevel.level(JUST_UNDER_MID), ActivityLevel.COARSE, "Knapp unter 360 ist grob")
	assert_eq(ActivityLevel.level(ActivityLevel.MID_M), ActivityLevel.SLEEP, "Bei 360 schläft es")
	assert_eq(ActivityLevel.level(1000.0), ActivityLevel.SLEEP, "Weit ist schlafend")


## Volle Stufen arbeiten jeden Frame, schlafende nie, grobe jeder 4. Frame.
func test_updates_curve() -> void:
	assert_true(ActivityLevel.updates(ActivityLevel.FULL, 3), "Volle arbeitet jeden Frame")
	assert_false(ActivityLevel.updates(ActivityLevel.SLEEP, 0), "Schlafende arbeitet nie")
	for frame: int in ROUND:
		var want: bool = frame % ActivityLevel.COARSE_EVERY == 0
		assert_eq(
			ActivityLevel.updates(ActivityLevel.COARSE, frame), want, "Grobe nur jeder 4. Frame"
		)


## Grobe Stufen bekommen die vierfache Framezeit, die anderen die normale.
func test_scaled_delta() -> void:
	assert_almost_eq(
		ActivityLevel.scaled_delta(ActivityLevel.COARSE, STEP),
		STEP * ActivityLevel.COARSE_EVERY,
		0.0001,
		"Grobe Zeit ist vierfach"
	)
	assert_eq(ActivityLevel.scaled_delta(ActivityLevel.FULL, STEP), STEP, "Volle Zeit bleibt")
	assert_eq(ActivityLevel.scaled_delta(ActivityLevel.SLEEP, STEP), STEP, "Schlafende Zeit bleibt")
