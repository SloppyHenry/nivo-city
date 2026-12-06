class_name ViewRanges
extends RefCounted
## The view distance table: a single source for all
## distances per view stage. Pure: no nodes, no side effects.

## View ends of the near column (everything) per stage, order NEAR, MEDIUM, FAR.
const NEAR_END: Array[float] = [220.0, 320.0, 420.0]
## View ends of the medium column (large things only) per stage.
const MID_END: Array[float] = [500.0, 800.0, 1200.0]
## View ends of the far column (light points only) per stage.
const GLOW_END: Array[float] = [1000.0, 1600.0, 2600.0]
## Value for [Camera3D.far] per stage; also the end of the depth fog.
const CAMERA_FAR: Array[float] = [1000.0, 1600.0, 2600.0]


## The view end of [column] for [stage]; both are counted like [SettingsOptions.ViewDistance].
static func end(stage: int, column: int) -> float:
	var columns: Array = [NEAR_END, MID_END, GLOW_END]
	var row: Array = columns[clampi(column, 0, columns.size() - 1)]
	return row[clampi(stage, 0, row.size() - 1)]


## The [Camera3D.far] value of the stage.
static func camera_far(stage: int) -> float:
	return CAMERA_FAR[clampi(stage, 0, CAMERA_FAR.size() - 1)]
