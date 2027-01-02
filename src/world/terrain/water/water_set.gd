class_name WaterSet
extends RefCounted
## Water bodies of the map as objects of their own (map key `gelaende.gewaesser`):
## rivers (line with width, depth and water level per point, level never rising along the
## flow) and lakes (seed point and level; the filled cells are derived from the heights).
## Sea and canal keep the global level ([constant TerrainTileMesher.WATER_LEVEL]).

## Floats per river point: x, z, width, depth, level.
const STRIDE := 5
const MAX_BODIES := 256
const MAX_POINTS := 5000
const MAX_WIDTH := 200.0
const MAX_DEPTH := 20.0

## One [PackedFloat32Array] per river ([constant STRIDE] values per point, source first).
var rivers: Array[PackedFloat32Array] = []
## One {"punkt": Vector2, "pegel": float, "zellen": PackedInt32Array, "box": Rect2} per lake.
var lakes: Array[Dictionary] = []
## Shore walls, quays, basins and dams ([WaterWorks], map key `gelaende.wasserbau`).
var works := WaterWorks.new()
## Harbour basins in the flat city water ([HarbourBasins], map key `gelaende.hafenbecken`).
var harbours := HarbourBasins.new()
## Grows with every change (views rebuild when it differs).
var version := 0

var _boxes: Array[Rect2] = []
var _lake_cells := {}


func is_empty() -> bool:
	return rivers.is_empty() and lakes.is_empty() and works.is_empty()


## Rivers and lakes only (what `gelaende.gewaesser` stores).
func has_bodies() -> bool:
	return not rivers.is_empty() or not lakes.is_empty()


## Replaces river [param i] (a fall was set into it).
func replace_river(i: int, r: PackedFloat32Array) -> void:
	rivers[i] = r
	_changed()


## Step height from which river drops show as waterfalls.
func set_fall_step(v: float) -> void:
	works.step = v
	_changed()


## Adds the water structure [param w] ([WaterWorks]).
func add_work(w: Dictionary) -> void:
	works.add(w)
	_changed()


func add_ladder(l: Dictionary) -> void:
	works.ladders.append(l)
	_changed()


## Removes every river and lake (the generator replaces them all).
func clear() -> void:
	rivers.clear()
	lakes.clear()
	_changed()


func add_river(r: PackedFloat32Array) -> void:
	rivers.append(r)
	_changed()


## Lake at [param seed] with level [param level] over the cells [param cells] of [param f].
func add_lake(f: HeightField, seed: Vector2, level: float, cells: PackedInt32Array) -> void:
	var box := Rect2(f.center_of(cells[0] % f.cols, cells[0] / f.cols), Vector2.ZERO)
	for ci: int in cells:
		box = box.expand(f.center_of(ci % f.cols, ci / f.cols))
	lakes.append({"punkt": seed, "pegel": level, "zellen": cells, "box": box.grow(f.cell * 2.0)})
	_changed()


## Harbour basin in the city water; [param cover] as in [member HarbourBasins.list].
func add_harbour(pts: PackedVector2Array, depth: float, cover: String) -> void:
	harbours = harbours.copy()
	harbours.add(pts, depth, cover)
	_changed()


## Removes the body under or nearest to [param p] within [param reach] m; true if one went.
func remove_near(f: HeightField, p: Vector2, reach: float) -> bool:
	var hit := find_near(f, p, reach)
	if hit.is_empty():
		return false
	match str(hit["sort"]):
		"ladder":
			works.ladders.remove_at(int(hit["index"]))
		"works":
			works.remove_near(p, reach)
		"lake":
			lakes.remove_at(int(hit["index"]))
		"harbour":
			harbours = harbours.copy()
			harbours.list.remove_at(int(hit["index"]))
		_:
			rivers.remove_at(int(hit["index"]))
	_changed()
	return true


## What [method remove_near] would take at [param p]: {"sort", "index", "name"}; empty if
## nothing is within [param reach] m.
func find_near(f: HeightField, p: Vector2, reach: float) -> Dictionary:
	var ladder := WaterLadders.index_near(works.ladders, p, reach)
	if ladder >= 0:
		return {"sort": "ladder", "index": ladder, "name": "Leiter"}
	var work := works.index_near(p, reach)
	if work >= 0:
		var kind := str(works.list[work]["art"])
		return {"sort": "works", "index": work, "name": WaterWorks.LABELS.get(kind, "Bauwerk")}
	var ci := f.idx(f.cell_of(p.x, p.y).x, f.cell_of(p.x, p.y).y)
	_index()
	if _lake_cells.has(ci):
		return {"sort": "lake", "index": int(_lake_cells[ci]), "name": "See"}
	var port := harbours.index_at(p)
	if port >= 0:
		return {"sort": "harbour", "index": port, "name": "Hafenbecken"}
	var best := -1
	var best_d := reach
	for i: int in rivers.size():
		var n := WaterBed.near(rivers[i], p)
		if not n.is_empty() and n[0] - n[1] < best_d:
			best_d = n[0] - n[1]
			best = i
	return {} if best < 0 else {"sort": "river", "index": best, "name": "Fluss"}


## Water level at (x, z) from a river or lake; NAN if no body covers the point.
func level_at(f: HeightField, x: float, z: float) -> float:
	var wl := works.level_at(f, x, z)
	if not is_nan(wl):
		return wl
	_index()
	var c := f.cell_of(x, z)
	if c.x >= 0 and c.y >= 0 and c.x < f.cols and c.y < f.rows:
		var li: Variant = _lake_cells.get(f.idx(c.x, c.y))
		if li != null:
			return float(lakes[int(li)]["pegel"])
	var p := Vector2(x, z)
	for i: int in rivers.size():
		if not _boxes[i].has_point(p):
			continue
		var n := WaterBed.near(rivers[i], p)
		if not n.is_empty() and n[0] <= n[1]:
			return n[3]
	return NAN


## true if a river (with its banks) or lake reaches into [param r].
func touches(r: Rect2) -> bool:
	if works.touches(r):
		return true
	_index()
	for b: Rect2 in _boxes:
		if b.intersects(r):
			return true
	for l: Dictionary in lakes:
		if (l["box"] as Rect2).intersects(r):
			return true
	return false


## Rectangles of everything that is only in one of this and [param old].
func boxes_unlike(old: WaterSet) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for pair: Array in [[self, old], [old, self]]:
		var here: WaterSet = pair[0]
		var there: WaterSet = pair[1]
		for i: int in here.rivers.size():
			if not there.rivers.has(here.rivers[i]):
				out.append(here.river_box(i))
		for l: Dictionary in here.lakes:
			if not there.lakes.has(l):
				out.append(l["box"])
		for w: Dictionary in here.works.list:
			if here.works.step != there.works.step or not there.works.list.has(w):
				out.append(w["box"])
	if works.step != old.works.step:  # any river may fall differently now
		for i: int in rivers.size():
			out.append(river_box(i))
	return out


## Bounding rectangle of river [param i] including the banks.
func river_box(i: int) -> Rect2:
	_index()
	return _boxes[i]


## Independent copy (the background mesher works on it while the editor changes the original).
func duplicate_set() -> WaterSet:
	var o := WaterSet.new()
	for r: PackedFloat32Array in rivers:
		o.rivers.append(r.duplicate())
	for l: Dictionary in lakes:
		o.lakes.append(l.duplicate(true))
	o.works = works.duplicate_works()
	o.harbours = harbours
	o.version = version
	o._index()
	return o


func _changed() -> void:
	version += 1
	_boxes.clear()
	_lake_cells.clear()


## Builds the lookup tables (river boxes, lake cells) once after a change.
func _index() -> void:
	if _boxes.size() == rivers.size() and (lakes.is_empty() or not _lake_cells.is_empty()):
		return
	_boxes.clear()
	for r: PackedFloat32Array in rivers:
		var box := Rect2(r[0], r[1], 0.0, 0.0)
		var grow := 0.0
		for i: int in range(0, r.size(), STRIDE):
			box = box.expand(Vector2(r[i], r[i + 1]))
			grow = maxf(grow, r[i + 2])
		_boxes.append(box.grow(grow * 1.5 + 8.0))
	_lake_cells.clear()
	for li: int in lakes.size():
		for ci: int in lakes[li]["zellen"] as PackedInt32Array:
			_lake_cells[ci] = li
