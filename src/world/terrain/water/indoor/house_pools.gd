class_name HousePools
extends RefCounted
## The basins that belong to houses (swimming halls, garden pools, fountains, whirlpools) as
## water of the game: their outlines come from the models ([BuildingPlaces]), the house's
## placement puts them into the world. [WaterQuery] asks here first, so figures wade, swim and
## make waves in them like in every other water, on the server too. [PoolView] draws them, and
## the ground of the city is cut open over them ([method cut]).


## One basin in the world.
class Pool:
	extends RefCounted
	var kind := ""
	## Model the basin belongs to and its number there.
	var model := ""
	## Outline (world xz) and the box around it.
	var rim := PackedVector2Array()
	var box := Rect2()
	## Height of the surface and of the floor (world).
	var level := 0.0
	var bed := 0.0

	## Whether a figure with the feet at [param p] is in this basin, and not on a floor above or
	## in a cellar below it.
	func holds(p: Vector3) -> bool:
		return p.y > bed - BELOW and p.y < level + ABOVE and covers(Vector2(p.x, p.z))

	func covers(p: Vector2) -> bool:
		return box.has_point(p) and Geometry2D.is_point_in_polygon(p, rim)

	func sample() -> WaterSample:
		var s := WaterSample.new()
		s.level = level
		s.bed = bed
		s.depth = level - bed
		return s


## Feet this far (m) below the floor or above the surface have nothing to do with a basin.
const BELOW := 1.0
const ABOVE := 1.8
## Edge (m) of the squares in which the basins are looked up.
const SQUARE := 32.0

static var list: Array[Pool] = []
static var _squares: Dictionary[Vector2i, Array] = {}


## Takes over the basins of all houses in [param buildings] (replaces the ones before).
static func use(buildings: Array[GlbPlacement]) -> void:
	clear()
	for b: GlbPlacement in buildings:
		add(b.group + "/" + b.model, b.transform)


static func add(model: String, xf: Transform3D) -> void:
	for rec: Dictionary in BuildingPlaces.basins(model):
		var p := Pool.new()
		p.kind = str(rec["art"])
		p.model = model
		for c: Vector2 in rec["umriss"]:
			var at := xf * Vector3(c.x, 0.0, c.y)
			p.rim.append(Vector2(at.x, at.z))
		p.box = Rect2(p.rim[0], Vector2.ZERO)
		for c: Vector2 in p.rim:
			p.box = p.box.expand(c)
		p.level = (xf * Vector3(0.0, float(rec["spiegel"]), 0.0)).y
		p.bed = (xf * Vector3(0.0, float(rec["grund"]), 0.0)).y
		list.append(p)
		for s: Vector2i in _squares_of(p.box):
			_squares.get_or_add(s, []).append(p)


static func clear() -> void:
	list.clear()
	_squares.clear()


## The basin at [param pos]: a Vector3 counts with its height, a Vector2 only on the map; null
## without one.
static func at(pos: Variant) -> Pool:
	if list.is_empty():
		return null
	var flat: Vector2 = Vector2(pos.x, pos.z) if pos is Vector3 else pos
	for p: Pool in _squares.get(Vector2i((flat / SQUARE).floor()), []):
		if p.holds(pos) if pos is Vector3 else p.covers(flat):
			return p
	return null


## Puts the basins into packed water samples ([method WaterQuery.at_many]) of [param points].
static func overlay(points: PackedVector2Array, samples: PackedFloat32Array) -> PackedFloat32Array:
	if list.is_empty() or points.is_empty():
		return samples
	var box := Rect2(points[0], Vector2.ZERO)
	for q: Vector2 in points:
		box = box.expand(q)
	var out := samples
	var n := WaterQuery.STRIDE
	for p: Pool in _in_box(box):
		if out.is_empty():
			out.resize(points.size() * n)
			for i: int in points.size():
				out[i * n] = NAN
		for i: int in points.size():
			if p.covers(points[i]):
				var s := i * n
				out[s] = p.level
				out[s + 1] = p.bed
				out[s + 2] = p.level - p.bed
				out[s + 3] = 0.0
				out[s + 4] = 0.0
	return out


## Level triangles [param tris] (three points each) without the parts over basins.
static func cut(tris: PackedVector3Array) -> PackedVector3Array:
	if list.is_empty():
		return tris
	var out := PackedVector3Array()
	for i: int in range(0, tris.size(), 3):
		var t := PackedVector2Array()
		for k: int in 3:
			t.append(Vector2(tris[i + k].x, tris[i + k].z))
		for q: Vector2 in cut_flat(t):
			out.append(Vector3(q.x, tris[i].y, q.y))
	return out


## Triangles [param tris] on the map (three points each) without the parts over basins.
static func cut_flat(tris: PackedVector2Array) -> PackedVector2Array:
	if list.is_empty():
		return tris
	var out := PackedVector2Array()
	for i: int in range(0, tris.size(), 3):
		var t := tris.slice(i, i + 3)
		var over := _in_box(Rect2(t[0], Vector2.ZERO).expand(t[1]).expand(t[2]))
		out.append_array(t if over.is_empty() else _open(t, over))
	return out


## Triangle [param tri] as triangles without the basins [param over], turning the same way.
static func _open(tri: PackedVector2Array, over: Array[Pool]) -> PackedVector2Array:
	var parts: Array[PackedVector2Array] = [tri]
	for p: Pool in over:
		var next: Array[PackedVector2Array] = []
		for part: PackedVector2Array in parts:
			next.append_array(_without(part, p))
		parts = next
	var clockwise := Geometry2D.is_polygon_clockwise(tri)
	var out := PackedVector2Array()
	for part: PackedVector2Array in parts:
		var idx := Geometry2D.triangulate_polygon(part)
		for i: int in range(0, idx.size(), 3):
			var t := PackedVector2Array([part[idx[i]], part[idx[i + 1]], part[idx[i + 2]]])
			if Geometry2D.is_polygon_clockwise(t) != clockwise:
				t.reverse()
			out.append_array(t)
	return out


## [param part] minus basin [param p]. Halved through the middle of the basin first, so no
## piece ever has a hole in it.
static func _without(part: PackedVector2Array, p: Pool) -> Array[PackedVector2Array]:
	var mid := p.box.get_center().x
	var far := 2.0e4
	var out: Array[PackedVector2Array] = []
	for x: float in [mid - far, mid]:
		var half := PackedVector2Array(
			[
				Vector2(x, -far),
				Vector2(x + far, -far),
				Vector2(x + far, far),
				Vector2(x, far),
			]
		)
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(part, half):
			for rest: PackedVector2Array in Geometry2D.clip_polygons(piece, p.rim):
				out.append(rest)
	return out


static func _squares_of(box: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lo := Vector2i((box.position / SQUARE).floor())
	var hi := Vector2i((box.end / SQUARE).floor())
	for x: int in range(lo.x, hi.x + 1):
		for y: int in range(lo.y, hi.y + 1):
			out.append(Vector2i(x, y))
	return out


static func _in_box(box: Rect2) -> Array[Pool]:
	var out: Array[Pool] = []
	for p: Pool in list:
		if p.box.intersects(box, true):
			out.append(p)
	return out
