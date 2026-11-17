extends "res://tests/test_case.gd"
## Tests für ViewRanges: die Sichtstufen-Tabelle aus Abschnitt 4.

## Stufe NEAR als Indexzahl.
const STAGE_NEAR: int = SettingsOptions.ViewDistance.NEAR
## Stufe FAR als Indexzahl.
const STAGE_FAR: int = SettingsOptions.ViewDistance.FAR


## Die drei Spalten der Stufe NEAR stehen exakt wie in der Tabelle.
func test_near_stage() -> void:
	assert_eq(ViewRanges.end(STAGE_NEAR, 0), 220.0, "Nah-Spalte der Stufe NEAR")
	assert_eq(ViewRanges.end(STAGE_NEAR, 1), 500.0, "Mittel-Spalte der Stufe NEAR")
	assert_eq(ViewRanges.end(STAGE_NEAR, 2), 1000.0, "Fern-Spalte der Stufe NEAR")


## Die drei Spalten der Stufe FAR stehen exakt wie in der Tabelle.
func test_far_stage() -> void:
	assert_eq(ViewRanges.end(STAGE_FAR, 0), 420.0, "Nah-Spalte der Stufe FAR")
	assert_eq(ViewRanges.end(STAGE_FAR, 1), 1200.0, "Mittel-Spalte der Stufe FAR")
	assert_eq(ViewRanges.end(STAGE_FAR, 2), 2600.0, "Fern-Spalte der Stufe FAR")


## Die Camera3D.far-Werte folgen der Tabelle; Ausgrenzen klemmen nach oben.
func test_camera_far_clamped() -> void:
	assert_eq(ViewRanges.camera_far(STAGE_NEAR), 1000.0, "Camera.far der Stufe NEAR")
	assert_eq(ViewRanges.camera_far(STAGE_FAR), 2600.0, "Camera.far der Stufe FAR")
	assert_eq(ViewRanges.camera_far(99), 2600.0, "Zu hohe Stufe klemmt auf FAR")
	assert_eq(ViewRanges.end(99, 0), 420.0, "Zu hohe Stufe klemmt auf FAR")


## Die Horizont-Fernebene folgt der Tabelle und klemmt außerhalb.
func test_horizon_far_clamped() -> void:
	assert_eq(ViewRanges.horizon_far(STAGE_NEAR), 3500.0, "Horizont der Stufe NEAR")
	assert_eq(ViewRanges.horizon_far(STAGE_FAR), 9000.0, "Horizont der Stufe FAR")
	assert_eq(ViewRanges.horizon_far(-3), 3500.0, "Zu niedrige Stufe klemmt auf NEAR")
	assert_eq(ViewRanges.horizon_far(99), 9000.0, "Zu hohe Stufe klemmt auf FAR")
