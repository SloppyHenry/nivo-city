extends "res://tests/test_case.gd"
## Tests for ViewRanges: the view-level table from section 4.

## Level NEAR as an index number.
const STAGE_NEAR: int = SettingsOptions.ViewDistance.NEAR
## Level FAR as an index number.
const STAGE_FAR: int = SettingsOptions.ViewDistance.FAR


## The three columns of level NEAR match the table exactly.
func test_near_stage() -> void:
	assert_eq(ViewRanges.end(STAGE_NEAR, 0), 220.0, "Nah-Spalte der Stufe NEAR")
	assert_eq(ViewRanges.end(STAGE_NEAR, 1), 500.0, "Mittel-Spalte der Stufe NEAR")
	assert_eq(ViewRanges.end(STAGE_NEAR, 2), 1000.0, "Fern-Spalte der Stufe NEAR")


## The three columns of level FAR match the table exactly.
func test_far_stage() -> void:
	assert_eq(ViewRanges.end(STAGE_FAR, 0), 420.0, "Nah-Spalte der Stufe FAR")
	assert_eq(ViewRanges.end(STAGE_FAR, 1), 1200.0, "Mittel-Spalte der Stufe FAR")
	assert_eq(ViewRanges.end(STAGE_FAR, 2), 2600.0, "Fern-Spalte der Stufe FAR")


## The Camera3D.far values follow the table; out-of-range values clamp upward.
func test_camera_far_clamped() -> void:
	assert_eq(ViewRanges.camera_far(STAGE_NEAR), 1000.0, "Camera.far der Stufe NEAR")
	assert_eq(ViewRanges.camera_far(STAGE_FAR), 2600.0, "Camera.far der Stufe FAR")
	assert_eq(ViewRanges.camera_far(99), 2600.0, "Zu hohe Stufe klemmt auf FAR")
	assert_eq(ViewRanges.end(99, 0), 420.0, "Zu hohe Stufe klemmt auf FAR")
