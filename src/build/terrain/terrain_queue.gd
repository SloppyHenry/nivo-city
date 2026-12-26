class_name TerrainQueue
extends RefCounted
## Queue for large terrain changes (generator, loading, undo across the whole map):
## tile meshes and house cells are processed with a time budget per frame so
## the frame rate stays smooth. Streets come last (background rebuild).

## Zeitbudget je Bild in ms.
const BUDGET_MS := 6.0
## Height change of a street in m from which its cell is rebuilt.
const HEIGHT_TOL := 0.03

var _items: Array[Callable] = []
## Total count at the start (for progress).
var _total := 0


func is_empty() -> bool:
	return _items.is_empty()


func progress() -> float:
	return 1.0 if _total == 0 else 1.0 - float(_items.size()) / float(_total)


## Queues [job] (runs in queue order).
func add(job: Callable) -> void:
	_items.append(job)
	_total = maxi(_total, _items.size())


## Queues [param job], which runs again and again as long as it returns true.
func add_while(job: Callable) -> void:
	add(func() -> void: _again(job))


func _again(job: Callable) -> void:
	if job.call():
		_items.push_front(func() -> void: _again(job))


func clear() -> void:
	_items.clear()
	_total = 0


## Processes tasks until the time budget is used up (at least one).
func run() -> void:
	var t0 := Time.get_ticks_usec()
	while not _items.is_empty():
		var job: Callable = _items.pop_front()
		job.call()
		if float(Time.get_ticks_usec() - t0) / 1000.0 >= BUDGET_MS:
			break
	if _items.is_empty():
		_total = 0


## Street cells (per [constant RoadStore.CELL]) in rectangle [area] including the junction margin.
static func road_cells(area: Rect2) -> Dictionary:
	var out := {}
	var rim := Vector2.ONE * RoadRebuild.REACH_SPOT
	var lo := RoadStore.cell_of(area.position - rim)
	var hi := RoadStore.cell_of(area.end + rim)
	for cx: int in range(lo.x, hi.x + 1):
		for cz: int in range(lo.y, hi.y + 1):
			out[Vector2i(cx, cz)] = true
	return out


## The [param n] cells from [param cells] closest to [param p].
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


## Cells from [param cells] sorted by distance to [param p] (near ones first).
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


## Cells of the streets, tracks and bridges whose height changed from [param old] to [param plan]
## by more than [constant HEIGHT_TOL] (segments with a changed point).
## The height of a new point is read from the old line with the same index.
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


## Height of line [param o] at the point nearest to [param p] (xz).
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
