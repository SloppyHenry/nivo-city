class_name TerrainQueue
extends RefCounted
## Warteschlange für große Geländeänderungen (Generator, Laden, Rückgängig über die ganze Karte):
## Kachel-Meshes und Häuser-Zellen werden mit einem Zeitbudget je Bild abgearbeitet, damit
## das Bild flüssig bleibt. Zuletzt kommen die Straßen (Hintergrund-Neubau).

## Zeitbudget je Bild in ms.
const BUDGET_MS := 6.0
## Höhenänderung einer Straße in m, ab der ihre Zelle neu gebaut wird.
const HEIGHT_TOL := 0.03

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


## Zellen aus [param cells] nach Abstand zu [param p] sortiert (nahe zuerst).
static func sorted(cells: Dictionary, p: Vector2) -> Array:
	var keys := cells.keys()
	keys.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return (
				(Vector2(a) * RoadStore.CELL).distance_squared_to(p)
				< (Vector2(b) * RoadStore.CELL).distance_squared_to(p)
			)
	)
	return keys


## Zellen der Straßen, Gleise und Brücken, deren Höhe sich von [param old] zu [param plan]
## um mehr als [constant HEIGHT_TOL] geändert hat (Segmente mit einem geänderten Punkt).
## Die Höhe eines neuen Punkts wird aus der alten Linie gleichen Indexes gelesen.
static func changed_cells(
	old: StreetPlanData, plan: StreetPlanData, area: Rect2 = Rect2(-1e9, -1e9, 2e9, 2e9)
) -> Dictionary:
	var lines: Array = []
	var spots: Array = []
	var reach := area.grow(TerrainFollow.STEP * (TerrainFollow.SMOOTH_PASSES + 1))
	for k: int in 3:
		var now: Array = [plan.roads, plan.tracks, plan.bridges][k]
		var was: Array = [old.roads, old.tracks, old.bridges][k]
		for i: int in now.size():
			var r: StreetPlanData.Poly = now[i]
			var o: StreetPlanData.Poly = was[i] if i < was.size() else null
			if not _near(r, reach):
				continue
			var same := o != null and o.points.size() == r.points.size()
			var moved: Array[bool] = []
			for j: int in r.points.size():
				var p := r.points[j]
				var y := o.points[j].y if same else (_y_on(o, p) if o != null else INF)
				moved.append(absf(p.y - y) > HEIGHT_TOL)
			for j: int in r.points.size():
				if not moved[j]:
					continue
				var a := Vector2(r.points[j].x, r.points[j].z)
				spots.append(a)
				for n: int in [j - 1, j + 1]:
					if n >= 0 and n < r.points.size():
						var b := Vector2(r.points[n].x, r.points[n].z)
						lines.append(PackedVector2Array([a, b]))
	return RoadRebuild.dirty_cells(lines, spots)


static func _near(r: StreetPlanData.Poly, box: Rect2) -> bool:
	for p: Vector3 in r.points:
		if box.has_point(Vector2(p.x, p.z)):
			return true
	return false


## Höhe der Linie [param o] am nächsten Punkt zu [param p] (xz).
static func _y_on(o: StreetPlanData.Poly, p: Vector3) -> float:
	var best := INF
	var y := p.y
	var q := Vector2(p.x, p.z)
	for i: int in o.points.size() - 1:
		var a := Vector2(o.points[i].x, o.points[i].z)
		var ab := Vector2(o.points[i + 1].x, o.points[i + 1].z) - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var d := q.distance_squared_to(a + ab * t)
		if d < best:
			best = d
			y = lerpf(o.points[i].y, o.points[i + 1].y, t)
	return y
