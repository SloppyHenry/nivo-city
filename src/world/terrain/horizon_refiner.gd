class_name HorizonRefiner
extends RefCounted
## Baut die feine Horizont-Mesh über die ganze Karte im Hintergrund (WorkerThreadPool).
##
## Der Bau dauert mehrere Sekunden; der Streamer legt darum zuerst die grobe Mesh
## und tauscht sie gegen diese, sobald [method take] eine fertige Kachel liefert.
## Rein: keine Nodes. Die Mesh selbst entsteht auf dem Mainthread.

## Schritt der feinen Horizont-Mesh in Metern.
const FINE_STEP := 40.0

var _task: int = -1
var _result: TerrainMesher.Tile = null
var _build: Callable = Callable()


## Merkt die Bau-Daten; der Bau startet erst beim ersten [method swap_into] (im Spiel,
## nicht in Tests, die den Streamer nur einrichten und nie in den Baum hängen).
func prepare(
	field: HeightField,
	uses: LandUseMap,
	from: Vector2,
	to: Vector2,
	drop: float,
	corridor: RoadCorridor = null
) -> void:
	_build = func() -> void:
		_result = TerrainMesher.build_area(field, uses, from, to, FINE_STEP, drop, corridor)


## Die fertige Kachel genau einmal; null, solange der Bau läuft oder schon abgeholt ist.
func take() -> TerrainMesher.Tile:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return null
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var tile := _result
	_result = null
	return tile


## Setzt die fertige feine Mesh in [target]; true, sobald getauscht wurde.
func swap_into(target: MeshInstance3D) -> bool:
	if _task < 0 and _build.is_valid():
		_task = WorkerThreadPool.add_task(_build, false, "Horizont fein")
		_build = Callable()
		return false
	var fine := take()
	if fine == null:
		return false
	target.mesh = TerrainMesher.mesh_from(fine)
	return true


## Wartet auf einen laufenden Bau (beim Verlassen des Baums, keine Leaks).
func wait() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
