class_name HouseBands
extends RefCounted
## Straßenbänder ([BuildingSnap.Band]) des aktuellen Netzes. Die Berechnung (Graph des ganzen
## Plans, rund 2,7 s) läuft im Hintergrund und startet nach jeder Straßenänderung neu; solange
## sie läuft, gelten die alten Bänder ([method get_bands] ohne [param wait]).

var _bands: Array[BuildingSnap.Band] = []
var _result: Array[BuildingSnap.Band] = []
var _task := -1
var _job_edits := -2
var _have_edits := -2
var _want_edits := -2
var _want_plan: StreetPlanData


## Merkt den gewünschten Stand ([param edits] zählt die Straßenänderungen) und startet nötigenfalls.
func request(plan: StreetPlanData, edits: int) -> void:
	_want_plan = plan
	_want_edits = edits
	poll()


## Sammelt ein fertiges Ergebnis ein und startet den nächsten Lauf.
func poll() -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_collect()
	if _task < 0 and _want_edits != _have_edits and _want_edits != _job_edits:
		_job_edits = _want_edits
		var plan := _want_plan
		_task = WorkerThreadPool.add_task(
			func() -> void: _result = BuildingSnap.bands_of(StreetGraph.build(plan))
		)


## Aktuelle Bänder; mit [param wait] erst, wenn sie zum gewünschten Stand gehören.
func get_bands(wait: bool = false) -> Array[BuildingSnap.Band]:
	while wait and _have_edits != _want_edits and (_task >= 0 or _job_edits != _want_edits):
		if _task < 0:
			poll()
		else:
			_collect_waiting()
	return _bands


func is_fresh() -> bool:
	return _have_edits == _want_edits


## Bänder, deren Umgebung das Rechteck um [param center] mit Halbkante [param r] berührt.
func near(center: Vector2, r: float, wait: bool = false) -> Array[BuildingSnap.Band]:
	var box := Rect2(center - Vector2(r, r), Vector2(r, r) * 2.0)
	var out: Array[BuildingSnap.Band] = []
	for b: BuildingSnap.Band in get_bands(wait):
		var lo := Vector2(minf(b.a.x, b.b.x), minf(b.a.y, b.b.y))
		var hi := Vector2(maxf(b.a.x, b.b.x), maxf(b.a.y, b.b.y))
		if Rect2(lo, hi - lo).grow(b.half).intersects(box):
			out.append(b)
	return out


## Wartet auf einen laufenden Lauf (vor dem Beenden oder Löschen).
func shutdown() -> void:
	if _task >= 0:
		_collect()


func _collect_waiting() -> void:
	_collect()
	poll()


func _collect() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_bands = _result
	_have_edits = _job_edits
