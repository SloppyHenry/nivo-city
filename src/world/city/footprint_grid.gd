class_name FootprintGrid
extends RefCounted
## Belegte Grundrisse mit Rasterindex: [method overlaps] prüft nur Polygone
## aus den Zellen, die das Umrissrechteck berührt, statt alle. Ergebnis
## gleich [method GlbPlacement.overlaps] über dieselbe Liste.

const CELL := 32.0

var _polys: Array[PackedVector2Array] = []
var _boxes: Array[Rect2] = []
var _cells: Dictionary = {}


## Raster aus [param polys] und den Grundrissen von [param placed].
static func from(polys: Array[PackedVector2Array], placed: Array[GlbPlacement]) -> FootprintGrid:
	var g := FootprintGrid.new()
	g.add_all(polys)
	for p: GlbPlacement in placed:
		g.add(p.footprint)
	return g


func add(poly: PackedVector2Array) -> void:
	var box := GlbPlacement.bounds(poly)
	var id := _polys.size()
	_polys.append(poly)
	_boxes.append(box)
	for c: Vector2i in _cells_of(box):
		# PackedInt32Array ist ein Werttyp: holen, ergänzen, zurückschreiben.
		var ids: PackedInt32Array = _cells.get(c, PackedInt32Array())
		ids.append(id)
		_cells[c] = ids


func add_all(polys: Array[PackedVector2Array]) -> void:
	for p: PackedVector2Array in polys:
		add(p)


## true, wenn [poly] einen der belegten Grundrisse schneidet.
func overlaps(poly: PackedVector2Array) -> bool:
	var box := GlbPlacement.bounds(poly)
	var seen := {}
	for c: Vector2i in _cells_of(box):
		if not _cells.has(c):
			continue
		for id: int in _cells[c] as PackedInt32Array:
			if seen.has(id) or not box.intersects(_boxes[id]):
				continue
			seen[id] = true
			if GlbPlacement.overlaps_one(poly, _polys[id]):
				return true
	return false


func size() -> int:
	return _polys.size()


static func _cells_of(box: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var x0 := floori(box.position.x / CELL)
	var y0 := floori(box.position.y / CELL)
	for x: int in range(x0, floori(box.end.x / CELL) + 1):
		for y: int in range(y0, floori(box.end.y / CELL) + 1):
			out.append(Vector2i(x, y))
	return out
