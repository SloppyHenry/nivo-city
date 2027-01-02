class_name FootprintGrid
extends RefCounted
## Occupied footprints with a grid index: [method overlaps] only checks polygons
## from the cells the bounding rectangle touches, instead of all. The result
## equals [method GlbPlacement.overlaps] over the same list.

const CELL := 32.0

var _polys: Array[PackedVector2Array] = []
var _boxes: Array[Rect2] = []
## Oberkante (y) je Grundriss; INF = unbegrenzt hoch.
var _tops := PackedFloat32Array()
var _cells: Dictionary = {}
var _native: RefCounted = null


func _init() -> void:
	if not Engine.is_editor_hint() and ClassDB.class_exists(&"FootprintGridNative"):
		_native = ClassDB.instantiate(&"FootprintGridNative") as RefCounted


## Grid from [param polys] and the footprints of [param placed].
static func from(polys: Array[PackedVector2Array], placed: Array[GlbPlacement]) -> FootprintGrid:
	var g := FootprintGrid.new()
	g.add_all(polys)
	g.add_placed(placed)
	return g


## Adds the footprints including top edge from [param placed]; open yards and
## gates one drives through are no walls.
func add_placed(placed: Array[GlbPlacement]) -> void:
	for p: GlbPlacement in placed:
		var key := YardModels.key_of(p)
		if not YardModels.has(key) and not SolidShapes.GATES.has(key):
			for part: PackedVector2Array in p.outlines():
				add(part, _top_of(p))


## Top edge of [param p] from the near mesh; INF if the model is missing.
static func _top_of(p: GlbPlacement) -> float:
	var key := "%s/%s" % [p.group, p.model]
	if p.group.is_empty() or not BuildingAssets.exists(key):
		return INF
	var aabb := p.transform * BuildingAssets.aabb(key)
	return aabb.end.y


func add(poly: PackedVector2Array, top: float = INF) -> void:
	if poly.size() < 3:
		return  # nothing to check without a footprint (e.g. roof parts)
	if _native != null:
		_native.call(&"add", poly, top)
	var box := GlbPlacement.bounds(poly)
	var id := _polys.size()
	_polys.append(poly)
	_boxes.append(box)
	_tops.append(top)
	for c: Vector2i in _cells_of(box):
		# PackedInt32Array is a value type: fetch, append, write back.
		var ids: PackedInt32Array = _cells.get(c, PackedInt32Array())
		ids.append(id)
		_cells[c] = ids


func add_all(polys: Array[PackedVector2Array]) -> void:
	for p: PackedVector2Array in polys:
		add(p)


## Footprints at least [param min_top] high (m, top edge), e.g. to hand them to Rust.
func polys(min_top: float = 0.0) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for id: int in _polys.size():
		if _tops[id] >= min_top:
			out.append(_polys[id])
	return out


## true if [poly] intersects one of the occupied footprints.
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


## true if [param p] lies inside a building (in the footprint and below its top edge).
func blocks(p: Vector3) -> bool:
	if _native != null:
		return bool(_native.call(&"blocks", p))
	var q := Vector2(p.x, p.z)
	var c := Vector2i(floori(q.x / CELL), floori(q.y / CELL))
	for id: int in _cells.get(c, PackedInt32Array()) as PackedInt32Array:
		if p.y < _tops[id] and _boxes[id].has_point(q):
			if Geometry2D.is_point_in_polygon(q, _polys[id]):
				return true
	return false


## [param p] pushed out of all footprints, with [param gap] distance to the wall.
## If p is free and farther than gap away, it comes back unchanged.
func push_out(p: Vector2, gap: float) -> Vector2:
	var q := p
	for _pass in 4:
		var moved := false
		var probe := Rect2(q - Vector2(gap, gap), Vector2(gap, gap) * 2.0)
		for c: Vector2i in _cells_of(probe):
			for id: int in _cells.get(c, PackedInt32Array()) as PackedInt32Array:
				if not _boxes[id].grow(gap).has_point(q):
					continue
				var poly := _polys[id]
				var at := _closest_on_ring(q, poly)
				var inside := Geometry2D.is_point_in_polygon(q, poly)
				if not inside and q.distance_to(at) >= gap:
					continue
				var out := (at - q) if inside else (q - at)
				if out.length_squared() < 1e-6:
					out = Vector2(1, 0)
				q = at + out.normalized() * gap
				moved = true
		if not moved:
			break
	return q


static func _closest_on_ring(p: Vector2, poly: PackedVector2Array) -> Vector2:
	var best := poly[0]
	for i: int in poly.size():
		var c := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		if p.distance_squared_to(c) < p.distance_squared_to(best):
			best = c
	return best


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
