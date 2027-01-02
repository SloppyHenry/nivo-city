class_name WaterWorks
extends RefCounted
## Water structures of the map (key `gelaende.wasserbau`): shore wall ("mauer"), quay ("kai"),
## harbour basin ("becken") and dam ("staumauer", with the lake it holds), plus the step
## height from which a drop in a river counts as a waterfall. Each structure is a dictionary
## {"art", "punkte" (PackedVector2Array), "offen" (PackedByteArray, basin edges without wall),
## "krone", "pegel", "tiefe", "seite" (land side of a wall line), "strasse" (dam)}; a dam also
## carries its lake cells ("zellen") and every structure its box ("box"), both derived.

const KINDS: Array[String] = ["mauer", "kai", "becken", "staumauer"]
const LABELS := {
	"mauer": "Ufermauer", "kai": "Kai", "becken": "Hafenbecken", "staumauer": "Staumauer"
}
const MAX_WORKS := 256
const MAX_POINTS := 500
## Default step height of a waterfall in m.
const STEP := 3.0

var list: Array[Dictionary] = []
## Ladders on the walls ([WaterLadders]).
var ladders: Array[Dictionary] = []
## Drop from which a river step is drawn as a waterfall (smaller ones as rapids), in m.
var step := STEP

var _packed: Array[PackedFloat32Array] = []
var _lake_cells := {}


func is_empty() -> bool:
	return list.is_empty() and ladders.is_empty()


## Adds [param w] (box is computed here).
func add(w: Dictionary) -> void:
	w["box"] = box_of(w)
	list.append(w)
	_reset()


## Removes the structure whose box contains [param p] and whose line is nearest; true if one.
func remove_near(p: Vector2, reach: float) -> bool:
	var best := index_near(p, reach)
	if best < 0:
		return false
	list.remove_at(best)
	_reset()
	return true


## Index of the structure at [param p] (nearest line within [param reach] m, or inside a
## basin); -1 if none.
func index_near(p: Vector2, reach: float) -> int:
	var best := -1
	var best_d := reach
	for i: int in list.size():
		var pts: PackedVector2Array = list[i]["punkte"]
		var closed := str(list[i]["art"]) == "becken"
		if closed and Geometry2D.is_point_in_polygon(p, pts):
			return i
		for k: int in pts.size() - (0 if closed else 1):
			var q := Geometry2D.get_closest_point_to_segment(p, pts[k], pts[(k + 1) % pts.size()])
			if q.distance_to(p) < best_d:
				best_d = q.distance_to(p)
				best = i
	return best


## Water level of a basin or dam lake at (x, z) on grid [param f]; NAN if none.
func level_at(f: HeightField, x: float, z: float) -> float:
	_index()
	var c := f.cell_of(x, z)
	var hit: Variant = _lake_cells.get(c.y * f.cols + c.x)
	if hit != null:
		return float(list[int(hit)]["pegel"])
	for w: Dictionary in list:
		if str(w["art"]) == "becken" and (w["box"] as Rect2).has_point(Vector2(x, z)):
			if Geometry2D.is_point_in_polygon(Vector2(x, z), w["punkte"] as PackedVector2Array):
				return float(w["pegel"])
	return NAN


func touches(r: Rect2) -> bool:
	for w: Dictionary in list:
		if (w["box"] as Rect2).intersects(r):
			return true
	return false


## Packed form for `WaterWorksNative` (kind, crest, level, depth, side, n, x, z, open …).
func packed() -> Array[PackedFloat32Array]:
	if _packed.size() == list.size():
		return _packed
	_packed.clear()
	for w: Dictionary in list:
		var pts: PackedVector2Array = w["punkte"]
		var open: PackedByteArray = w.get("offen", PackedByteArray())
		var v := PackedFloat32Array(
			[KINDS.find(str(w["art"])), w["krone"], w["pegel"], w["tiefe"], w["seite"], pts.size()]
		)
		for i: int in pts.size():
			v.append_array(
				PackedFloat32Array(
					[pts[i].x, pts[i].y, 1.0 if i < open.size() and open[i] else 0.0]
				)
			)
		_packed.append(v)
	return _packed


func duplicate_works() -> WaterWorks:
	var o := WaterWorks.new()
	for w: Dictionary in list:
		o.list.append(w.duplicate(true))
	o.ladders = ladders.duplicate(true)
	o.step = step
	o.packed()
	o._index()
	return o


## Area a structure shapes (walls: land and dredged strip; dam: body and its lake).
static func box_of(w: Dictionary) -> Rect2:
	var pts: PackedVector2Array = w["punkte"]
	var box := Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		box = box.expand(p)
	return box.grow(70.0 if str(w["art"]) == "staumauer" else 32.0)


func _reset() -> void:
	_packed.clear()
	_lake_cells.clear()


func _index() -> void:
	if not _lake_cells.is_empty():
		return
	for i: int in list.size():
		for ci: int in list[i].get("zellen", PackedInt32Array()) as PackedInt32Array:
			_lake_cells[ci] = i
	if _lake_cells.is_empty():
		_lake_cells[-1] = -1  # marks "indexed" without lakes
