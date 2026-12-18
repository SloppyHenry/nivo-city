class_name WaterMesh
extends RefCounted
## Surface meshes of the water bodies: a band along each river on its level and a sheet over
## each lake. The band reaches under the banks, so the terrain cuts the visible shoreline.
## UV: x across (-1 … 1 = water's edge), y along the flow in m (lakes: world xz).
## COLOR: r = water depth (0 … 1 for 0 … 4 m), g = gradient (rapids), b = 1 river / 0 lake.

## Band cross-section in half widths (beyond ±1 it lies under the bank).
const ACROSS: Array[float] = [-1.35, -0.7, 0.0, 0.7, 1.35]
## Depth for full color in m.
const DEEP := 4.0
## Gradient that counts as a full rapid.
const RAPID := 0.12


## Mesh arrays of the river [param r] (packed like [WaterSet]); empty for < 2 points.
static func river(r: PackedFloat32Array) -> Array:
	var n := r.size() / WaterSet.STRIDE
	if n < 2:
		return []
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var along := 0.0
	for i: int in n:
		var p := _pt(r, i)
		var q := _pt(r, mini(i + 1, n - 1))
		var o := _pt(r, maxi(i - 1, 0))
		if i > 0:
			along += p.distance_to(o)
		var dir := (q - o).normalized()
		var side := Vector2(-dir.y, dir.x)
		var half := r[i * WaterSet.STRIDE + 2] * 0.5
		var depth := r[i * WaterSet.STRIDE + 3]
		var level := r[i * WaterSet.STRIDE + 4]
		var drop := _level(r, maxi(i - 1, 0)) - _level(r, mini(i + 1, n - 1))
		var grade := clampf(drop / maxf(o.distance_to(q), 0.1) / RAPID, 0.0, 1.0)
		for s: float in ACROSS:
			var xz := p + side * s * half
			verts.append(Vector3(xz.x, level - TerrainMesh.SINK, xz.y))
			uvs.append(Vector2(s, along))
			var d := depth * maxf(1.0 - s * s, 0.0)
			cols.append(Color(clampf(d / DEEP, 0.0, 1.0), grade, 1.0))
	return _pack(verts, uvs, cols, _strip_indices(n, ACROSS.size()))


## Mesh arrays of lake [param lake] on grid [param f]: its cells plus one ring of cells.
static func lake(f: HeightField, lake: Dictionary) -> Array:
	var cells: PackedInt32Array = lake["zellen"]
	if cells.is_empty():
		return []
	var level := float(lake["pegel"])
	var grown := {}
	for ci: int in cells:
		for dz: int in range(-1, 2):
			for dx: int in range(-1, 2):
				grown[Vector2i(ci % f.cols + dx, ci / f.cols + dz)] = true
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var corner := {}
	for c: Vector2i in grown:
		var q: Array[int] = []
		for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var key := c + k
			if not corner.has(key):
				var xz := f.origin + Vector2(key) * f.cell
				corner[key] = verts.size()
				verts.append(Vector3(xz.x, level - TerrainMesh.SINK, xz.y))
				uvs.append(xz)
				var d := level - f.height_at(xz.x, xz.y)
				cols.append(Color(clampf(d / DEEP, 0.0, 1.0), 0.0, 0.0))
			q.append(int(corner[key]))
		idx.append_array(PackedInt32Array([q[0], q[1], q[2], q[1], q[3], q[2]]))
	return _pack(verts, uvs, cols, idx)


## Triangles of [param arrays] in world space (for [WaterMist]).
static func triangles(arrays: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
		out.append(verts[i])
	return out


static func _pt(r: PackedFloat32Array, i: int) -> Vector2:
	return Vector2(r[i * WaterSet.STRIDE], r[i * WaterSet.STRIDE + 1])


static func _level(r: PackedFloat32Array, i: int) -> float:
	return r[i * WaterSet.STRIDE + 4]


static func _strip_indices(n: int, m: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in n - 1:
		for s: int in m - 1:
			var a := i * m + s
			out.append_array(PackedInt32Array([a, a + m, a + 1, a + 1, a + m, a + m + 1]))
	return out


static func _pack(
	verts: PackedVector3Array,
	uvs: PackedVector2Array,
	cols: PackedColorArray,
	idx: PackedInt32Array
) -> Array:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_INDEX] = idx
	return a
