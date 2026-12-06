class_name NeighbourIndex
extends RefCounted
## Neighbour rule for building placement: the same model must never stand directly next to
## itself. Stores the footprint bounding boxes of placed buildings per model key in a coarse grid
## and answers whether a new footprint of a model would touch one of its twins.
## Used by [BlockBuildingPlanner] (generator) and [BuildingFiller] (build mode).

## Two footprints closer than this (m, bounding boxes) count as neighbours.
const DIST := 6.0
const CELL := 32.0

## Vector2i cell -> Array of [key, Rect2].
var _cells := {}


## Registers a placed building [param key] with footprint [param poly].
func add(key: String, poly: PackedVector2Array) -> void:
	if poly.is_empty():
		return
	var box := box_of(poly)
	for c: Vector2i in _cells_of(box):
		if not _cells.has(c):
			_cells[c] = []
		(_cells[c] as Array).append([key, box])


## True if a building [param key] at [param poly] would stand next to the same model.
func clashes(key: String, poly: PackedVector2Array) -> bool:
	if poly.is_empty():
		return false
	var box := box_of(poly).grow(DIST)
	for c: Vector2i in _cells_of(box):
		for e: Array in _cells.get(c, []):
			if str(e[0]) == key and box.intersects(e[1] as Rect2):
				return true
	return false


## Bounding box of a footprint.
static func box_of(poly: PackedVector2Array) -> Rect2:
	var box := Rect2(poly[0], Vector2.ZERO)
	for v: Vector2 in poly:
		box = box.expand(v)
	return box


## Index of [param placed] (key "group/model").
static func from_placements(placed: Array[GlbPlacement]) -> NeighbourIndex:
	var idx := NeighbourIndex.new()
	for p: GlbPlacement in placed:
		idx.add(p.group + "/" + p.model, p.footprint)
	return idx


## Index of the houses in [param cells] around block [param poly] (radius [param r]),
## without [param skip] (houses that are about to be replaced).
static func around(
	cells: HouseCells, poly: PackedVector2Array, r: float, skip: Array
) -> NeighbourIndex:
	var placed: Array[GlbPlacement] = []
	for p: GlbPlacement in cells.houses_near(BuildingOverrides.centroid_of(poly), r, true):
		if not skip.has(p):
			placed.append(p)
	return from_placements(placed)


## Pairs of neighbouring same-model buildings in [param keys]/[param polys] (for tests).
static func count_twins(keys: Array[String], polys: Array[PackedVector2Array]) -> int:
	var n := 0
	for i: int in keys.size():
		var a := box_of(polys[i]).grow(DIST - 0.01)
		for j: int in range(i + 1, keys.size()):
			if keys[i] == keys[j] and a.intersects(box_of(polys[j])):
				n += 1
	return n


static func _cells_of(box: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for z: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			out.append(Vector2i(x, z))
	return out
