class_name TerrainEncodeJob
extends RefCounted
## Kodiert das Höhengitter im Hintergrund ([TerrainCodec], ≈ 17 ms für die ganze Karte), damit
## das Strichende nicht darauf wartet. Arbeitet auf einer Kopie des Gitters.

var _task := -1
var _snap: HeightField
var _out: Dictionary = {}


## Startet das Kodieren einer Kopie von [param f]; ein laufender Auftrag wird zuerst beendet.
func start(f: HeightField) -> void:
	abandon()
	_snap = HeightField.create(f.area(), f.cell)
	_snap.copy_from(f)
	_out = {}
	_task = WorkerThreadPool.add_task(_run, false, "Gelaende-Kodieren")


func is_running() -> bool:
	return _task >= 0


func is_done() -> bool:
	return _task >= 0 and WorkerThreadPool.is_task_completed(_task)


## Wartet nötigenfalls und liefert das Wörterbuch für `gelaende` (leer: flaches Gelände).
func finish() -> Dictionary:
	abandon()
	var out := _out
	_out = {}
	_snap = null
	return out


## Wartet auf einen laufenden Auftrag (das Ergebnis bleibt in [method finish] abrufbar).
func abandon() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _run() -> void:
	_out = TerrainCodec.encode(_snap)
