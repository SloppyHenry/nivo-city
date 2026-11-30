extends RefCounted
## Neue Fern-Geometrie aus dem Nah-Mesh: Oberfläche in Voxel gerastert, nur von außen
## erreichbare Seiten, gleiche Ebenen zu Rechtecken zusammengefasst.

## Höchstzahl der Rechtecke je Modell (zwei Dreiecke je Rechteck).
const MAX_QUADS := 1600
const FIRST_SIZE := 0.4
const GROW := 1.2
const DIRS: Array[Vector3i] = [
	Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD
]


## Rechtecke als [Ecke, Kante u, Kante v, Normale].
static func build(faces: PackedVector3Array, box: AABB) -> Array:
	var size := FIRST_SIZE
	while true:
		var quads := _quads(faces, box, size)
		if quads.size() <= MAX_QUADS:
			return quads
		size *= GROW
	return []


static func _quads(faces: PackedVector3Array, box: AABB, size: float) -> Array:
	var dim := Vector3i((box.size / size).ceil()).max(Vector3i.ONE)
	var solid := {}
	for t: int in range(0, faces.size(), 3):
		_raster(solid, faces[t], faces[t + 1], faces[t + 2], box, size, dim)
	var outside := _flood(solid, dim)
	var out: Array = []
	for d: Vector3i in DIRS:
		var slices := {}
		var axis := d.abs().max_axis_index()
		for c: Vector3i in solid:
			if outside.has(c + d):
				if not slices.has(c[axis]):
					slices[c[axis]] = {}
				slices[c[axis]][Vector2i(c[(axis + 1) % 3], c[(axis + 2) % 3])] = true
		for s: int in slices:
			_merge(out, slices[s], s, d, box, size)
	return out


## Punktraster über das Dreieck; knapp hinter der Fläche, damit Wände nicht dicker werden.
static func _raster(
	solid: Dictionary, a: Vector3, b: Vector3, c: Vector3, box: AABB, size: float, dim: Vector3i
) -> void:
	var n := (c - a).cross(b - a).normalized()
	var longest := maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a)))
	var steps := maxi(1, ceili(longest / (size * 0.5)))
	for i: int in steps + 1:
		for j: int in steps + 1 - i:
			var p := a + (b - a) * (float(i) / steps) + (c - a) * (float(j) / steps)
			var cell := Vector3i(((p - n * 0.02 - box.position) / size).floor())
			solid[cell.clamp(Vector3i.ZERO, dim - Vector3i.ONE)] = true


## Von außen erreichbare leere Zellen.
static func _flood(solid: Dictionary, dim: Vector3i) -> Dictionary:
	var start := -Vector3i.ONE
	var seen := {start: true}
	var todo: Array[Vector3i] = [start]
	while not todo.is_empty():
		var c: Vector3i = todo.pop_back()
		for d: Vector3i in DIRS:
			var n := c + d
			if seen.has(n) or solid.has(n) or n != n.clamp(-Vector3i.ONE, dim):
				continue
			seen[n] = true
			todo.append(n)
	return seen


## Zellen einer Ebene gierig zu Rechtecken zusammenfassen.
static func _merge(
	out: Array, cells: Dictionary, slice: int, d: Vector3i, box: AABB, size: float
) -> void:
	var axis := d.abs().max_axis_index()
	var keys := cells.keys()
	keys.sort()
	for k: Vector2i in keys:
		if not cells.has(k):
			continue
		var h := 1
		while cells.has(k + Vector2i(0, h)):
			h += 1
		var w := 1
		while _row_full(cells, k + Vector2i(w, 0), h):
			w += 1
		for x: int in w:
			for y: int in h:
				cells.erase(k + Vector2i(x, y))
		var corner := Vector3.ZERO
		corner[axis] = slice + (1 if d[axis] > 0 else 0)
		corner[(axis + 1) % 3] = k.x
		corner[(axis + 2) % 3] = k.y
		var u := Vector3.ZERO
		u[(axis + 1) % 3] = w * size
		var v := Vector3.ZERO
		v[(axis + 2) % 3] = h * size
		out.append([box.position + corner * size, u, v, Vector3(d)])


static func _row_full(cells: Dictionary, from: Vector2i, h: int) -> bool:
	for y: int in h:
		if not cells.has(from + Vector2i(0, y)):
			return false
	return true
