class_name TerrainQueue
extends RefCounted
## Warteschlange für große Geländeänderungen (Generator, Laden, Rückgängig über die ganze Karte):
## Kachel-Meshes und Häuser-Zellen werden mit einem Zeitbudget je Bild abgearbeitet, damit
## das Bild flüssig bleibt. Zuletzt kommen die Straßen (Hintergrund-Neubau).

## Zeitbudget je Bild in ms.
const BUDGET_MS := 6.0

var _items: Array[Callable] = []
## Gesamtzahl beim Start (für den Fortschritt).
var _total := 0


func is_empty() -> bool:
	return _items.is_empty()


func progress() -> float:
	return 1.0 if _total == 0 else 1.0 - float(_items.size()) / float(_total)


## Reiht [job] ein (läuft in der Reihenfolge des Einreihens).
func add(job: Callable) -> void:
	_items.append(job)
	_total = maxi(_total, _items.size())


func clear() -> void:
	_items.clear()
	_total = 0


## Arbeitet Aufgaben ab, bis das Zeitbudget aufgebraucht ist (mindestens eine).
func run() -> void:
	var t0 := Time.get_ticks_usec()
	while not _items.is_empty():
		var job: Callable = _items.pop_front()
		job.call()
		if float(Time.get_ticks_usec() - t0) / 1000.0 >= BUDGET_MS:
			break
	if _items.is_empty():
		_total = 0


## Straßenzellen (je [constant RoadStore.CELL]) im Rechteck [area] samt Kreuzungsrand.
static func road_cells(area: Rect2) -> Dictionary:
	var out := {}
	var rim := Vector2.ONE * RoadRebuild.REACH_SPOT
	var lo := RoadStore.cell_of(area.position - rim)
	var hi := RoadStore.cell_of(area.end + rim)
	for cx: int in range(lo.x, hi.x + 1):
		for cz: int in range(lo.y, hi.y + 1):
			out[Vector2i(cx, cz)] = true
	return out


## Die [param n] Zellen aus [param cells], die [param p] am nächsten liegen.
static func nearest(cells: Dictionary, p: Vector2, n: int) -> Dictionary:
	var keys := cells.keys()
	keys.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return (
				(Vector2(a) * RoadStore.CELL).distance_to(p)
				< (Vector2(b) * RoadStore.CELL).distance_to(p)
			)
	)
	var out := {}
	for c: Vector2i in keys.slice(0, n):
		out[c] = true
	return out


## Zellen der Straßen und Gleise von [param plan] nahe [param area]: Linienstücke mit einem Punkt
## im Bereich samt Glättungsreichweite (die Höhe hängt über das Glätten an den Nachbarpunkten).
static func affected(area: Rect2, plan: StreetPlanData) -> Dictionary:
	var lines: Array = []
	var spots: Array = []
	var reach := area.grow(
		TerrainFollow.STEP * TerrainFollow.SMOOTH_PASSES + RoadRebuild.REACH_SPOT
	)
	for list: Array in [plan.roads, plan.tracks, plan.bridges]:
		for r: StreetPlanData.Poly in list:
			var n := r.points.size()
			for i: int in n:
				var a := Vector2(r.points[i].x, r.points[i].z)
				var b := Vector2(r.points[mini(i + 1, n - 1)].x, r.points[mini(i + 1, n - 1)].z)
				if reach.has_point(a) or reach.has_point(b):
					lines.append(PackedVector2Array([a, b]))
					spots.append(a)
	return RoadRebuild.dirty_cells(lines, spots)
