class_name BuildHistoryStep
extends RefCounted
## Wendet einen Schritt aus [BuildHistory] auf die Bau-Werkzeuge an (aus
## [BuildMode] ausgelagert). Sperrt Solange laufende Hintergrundaufgaben.


## Rückgängig ([param forward] = false) oder Wiederholen anwenden.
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
