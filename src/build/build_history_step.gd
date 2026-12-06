class_name BuildHistoryStep
extends RefCounted
## Applies a step from [BuildHistory] to the build tools (split out of
## [BuildMode]). Blocked while background tasks are running.


## Applies undo ([param forward] = false) or redo.
static func apply(
	forward: bool,
	history: BuildHistory,
	houses: BuildHouses,
	roads: BuildRoads,
	terrain: BuildTerrain
) -> void:
	if houses.actions.is_busy() or terrain.is_busy():
		return
	var state := history.redo() if forward else history.undo()
	houses.restore(roads, state)
	terrain.restore()
