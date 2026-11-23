class_name RoadRebuild
extends RefCounted
## Teil-Neubau der Straßen: die geänderten Zellen werden zu Fenstern gebündelt
## (höchstens [constant CHUNK] × [constant CHUNK] Zellen), jedes Fenster wird aus einem
## Teilplan mit Rand gebaut (parallel im [WorkerThreadPool]), auf das Fenster
## zugeschnitten und in den [RoadStore] eingesetzt.

## Zellen je Fensterkante.
const CHUNK := 2
## Rand des Teilplans um das Fenster in m (größer als Kreuzungs-Abzüge und Stummel).
const RIM := 24.0
## Ausdehnung der geänderten Fläche um eine Linie bzw. um Enden/Kreuzungen in m.
const REACH_LINE := 14.0
const REACH_SPOT := 26.0

var last_ms := 0.0
var last_windows := 0
var last_cells := 0
## Zeiten des letzten Laufs in ms: bauen (parallel), einsetzen, Kachel-Meshes.
var t_build := 0.0
var t_replace := 0.0
var t_flush := 0.0
## Dauer je Fenster des letzten Laufs in ms.
var win_ms: Array[float] = []


## Zellen, die eine Änderung berühren: ein Streifen entlang der Linien ([constant REACH_LINE])
## und ein Umkreis um die [spots] (Enden, Kreuzungen: [constant REACH_SPOT]).
static func dirty_cells(lines: Array, spots: Array = [], line_only: bool = false) -> Dictionary:
	var out := {}
	for line: PackedVector2Array in lines:
		for i: int in line.size():
			var a := line[i]
			var b := line[i + 1] if i + 1 < line.size() else line[i]
			var steps := maxi(1, ceili(a.distance_to(b) / 8.0))
			for k: int in steps + 1:
				_mark(out, a.lerp(b, float(k) / float(steps)), REACH_LINE)
		if spots.is_empty() and not line_only:
			_mark(out, line[0], REACH_SPOT)
			_mark(out, line[line.size() - 1], REACH_SPOT)
	if not line_only:
		for p: Vector2 in spots:
			_mark(out, p, REACH_SPOT)
	return out


static func _mark(out: Dictionary, p: Vector2, reach: float) -> void:
	var lo := RoadStore.cell_of(p - Vector2(reach, reach))
	var hi := RoadStore.cell_of(p + Vector2(reach, reach))
	for cx: int in range(lo.x, hi.x + 1):
		for cz: int in range(lo.y, hi.y + 1):
			out[Vector2i(cx, cz)] = true


## Bündelt Zellen zu Fensterrechtecken (an Zellen ausgerichtet).
static func windows(cells: Dictionary) -> Array[Rect2]:
	var groups := {}
	for c: Vector2i in cells:
		var g := Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))
		if not groups.has(g):
			groups[g] = Rect2i(c, Vector2i.ONE)
		else:
			groups[g] = (groups[g] as Rect2i).expand(c).expand(c + Vector2i.ONE)
	var out: Array[Rect2] = []
	for g: Vector2i in groups:
		var r: Rect2i = groups[g]
		out.append(Rect2(Vector2(r.position) * RoadStore.CELL, Vector2(r.size) * RoadStore.CELL))
	return out


## Fläche eines Fensters: Teilplan, Graph, alle Flächen, zugeschnitten auf [rect].
static func build_window(
	plan: StreetPlanData, ground: GroundHeight, rect: Rect2, rim: float = RIM
) -> Dictionary:
	var sub := RoadSubPlan.make(plan, rect, rim)
	var surfs := RoadSurfaces.build_plan(sub, ground)
	var out := {}
	for label: String in surfs:
		var part := SurfaceCells.to_rect(surfs[label], rect)
		if part.tris > 0:
			out[label] = part
	return out


## Ein laufender Teil-Neubau: Fenster, Ergebnisse, Gruppen-Aufgabe, Startzeit.
class Job:
	extends RefCounted
	var wins: Array[Rect2] = []
	var results: Array = []
	var times: Array[float] = []
	var task := -1
	var t0 := 0
	var cells := 0

	func is_done() -> bool:
		return task < 0 or WorkerThreadPool.is_group_task_completed(task)


## Startet den Bau aller Fenster zu [dirty] (Zellmenge) im Hintergrund.
func start(plan: StreetPlanData, ground: GroundHeight, dirty: Dictionary) -> Job:
	var j := Job.new()
	j.t0 = Time.get_ticks_usec()
	j.wins = windows(dirty)
	j.cells = dirty.size()
	j.results.resize(j.wins.size())
	j.times.resize(j.wins.size())
	if j.wins.is_empty():
		return j
	var work := func(i: int) -> void:
		var w0 := Time.get_ticks_usec()
		j.results[i] = build_window(plan, ground, j.wins[i])
		j.times[i] = float(Time.get_ticks_usec() - w0) / 1000.0
	j.task = WorkerThreadPool.add_group_task(work, j.wins.size(), -1, true, "Strassen-Neubau")
	return j


## Wartet auf [job], setzt die Ergebnisse in [store] ein; liefert die berührten Kacheln.
func finish(store: RoadStore, job: Job) -> Array:
	if job.task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(job.task)
	var t1 := Time.get_ticks_usec()
	var touched := {}
	for i: int in job.wins.size():
		for t: Vector2i in store.replace_rect(job.wins[i], job.results[i]):
			touched[t] = true
	var t2 := Time.get_ticks_usec()
	store.flush(touched.keys())
	var t3 := Time.get_ticks_usec()
	win_ms = job.times
	t_build = float(t1 - job.t0) / 1000.0
	t_replace = float(t2 - t1) / 1000.0
	t_flush = float(t3 - t2) / 1000.0
	last_windows = job.wins.size()
	last_cells = job.cells
	last_ms = float(t3 - job.t0) / 1000.0
	return touched.keys()


## Wartet auf [job] und verwirft die Ergebnisse (Beenden, Szenenwechsel).
func abandon(job: Job) -> void:
	if job != null and job.task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(job.task)
		job.task = -1


## Baut und setzt sofort ein (blockiert bis fertig).
func run(store: RoadStore, plan: StreetPlanData, ground: GroundHeight, dirty: Dictionary) -> Array:
	return finish(store, start(plan, ground, dirty))
