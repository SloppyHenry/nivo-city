class_name WaterMesh
extends RefCounted
## Surface meshes of the water bodies: a band along each river on its level and a sheet over
## each lake. The band reaches under the banks, so the terrain cuts the visible shoreline.
## UV: x across (-1 … 1 = water's edge), y along the flow in m (lakes: world xz).
## COLOR: r = water depth (0 … 1 for 0 … 4 m), g = gradient (rapids), b = 1 river / 0 lake,
## a = half width / [constant WIDE] (rivers). TANGENT: across the river.

## Band cross-section in half widths (beyond ±1 it lies under the bank).
const ACROSS: Array[float] = [-1.35, -0.7, 0.0, 0.7, 1.35]
## Depth for full color in m.
const DEEP := 4.0
## Gradient that counts as a full rapid.
const RAPID := 0.12
## Half width in m that COLOR.a = 1 stands for.
const WIDE := 64.0
## Water depth (as COLOR.r) from which the mist is complete.
const MIST_DEPTH := 0.25
const PLACE_STEP := 40.0
## Distance in m from the line of a dam within which there is no such place.
const DAM_CLEAR := 25.0


## Mesh arrays of the river [param r] (packed like [WaterSet]); empty for < 2 points.
static func river(r: PackedFloat32Array) -> Array:
	var n := r.size() / WaterSet.STRIDE
	if n < 2:
		return []
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var tangents := PackedFloat32Array()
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
			cols.append(Color(clampf(d / DEEP, 0.0, 1.0), grade, 1.0, minf(half / WIDE, 1.0)))
			tangents.append_array(PackedFloat32Array([side.x, 0.0, side.y, 1.0]))
	var out := _pack(verts, uvs, cols, _strip_indices(n, ACROSS.size()))
	out[Mesh.ARRAY_TANGENT] = tangents
	return out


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


## Tangents along x for [param n] vertices of standing water.
static func flat_tangents(n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n * 4)
	for i: int in n:
		out[i * 4] = 1.0
		out[i * 4 + 3] = 1.0
	return out


## Colors of [method triangles] for the mist: alpha = share of the mist, 0 on dry land and where
## a dam lake of [param f] covers the river (its surface would cut through the layers).
static func mist_colors(arrays: Array, f: HeightField) -> PackedColorArray:
	var out := PackedColorArray()
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var share := PackedFloat32Array()
	for i: int in verts.size():
		var over := f.water_height_at(verts[i].x, verts[i].z) - TerrainMesh.SINK - verts[i].y
		var a := smoothstep(0.0, MIST_DEPTH, cols[i].r)
		share.append(0.0 if not is_nan(over) and over > 0.1 else a)
	for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
		out.append(Color(1.0, 1.0, 1.0, share[i]))
	return out


## Places on the water of [param f], about [constant PLACE_STEP] m apart (for [CityMirror]).
static func places(f: HeightField) -> PackedVector3Array:
	var out := PackedVector3Array()
	for r: PackedFloat32Array in f.waters.rivers:
		var last := Vector2.INF
		for i: int in r.size() / WaterSet.STRIDE:
			var p := _pt(r, i)
			var near_last := last != Vector2.INF and p.distance_to(last) < PLACE_STEP
			if not near_last and not _in_dam(f, p):
				last = p
				# A dam lake can cover the river.
				var over := f.water_height_at(p.x, p.y)
				var y := _level(r, i) if is_nan(over) else maxf(over, _level(r, i))
				out.append(Vector3(p.x, y - TerrainMesh.SINK, p.y))
	var every := maxi(1, roundi(PLACE_STEP / f.cell))
	for l: Dictionary in f.waters.lakes + f.waters.works.list:
		var y := float(l["pegel"]) - TerrainMesh.SINK
		for ci: int in l.get("zellen", PackedInt32Array()) as PackedInt32Array:
			var c := Vector2i(ci % f.cols, ci / f.cols)
			if c.x % every == 0 and c.y % every == 0:
				var p := f.center_of(c.x, c.y)
				out.append(Vector3(p.x, y, p.y))
		if str(l.get("art", "")) == "becken":
			var pts: PackedVector2Array = l["punkte"]
			var mid := (pts[0] + pts[2]) * 0.5
			out.append(Vector3(mid.x, y, mid.y))
	return out


static func _in_dam(f: HeightField, p: Vector2) -> bool:
	for w: Dictionary in f.waters.works.list:
		if str(w["art"]) == "staumauer":
			var pts: PackedVector2Array = w["punkte"]
			var q := Geometry2D.get_closest_point_to_segment(p, pts[0], pts[1])
			if q.distance_to(p) < DAM_CLEAR:
				return true
	return false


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
	var up := PackedVector3Array()
	up.resize(verts.size())
	up.fill(Vector3.UP)
	a[Mesh.ARRAY_NORMAL] = up
	a[Mesh.ARRAY_TANGENT] = flat_tangents(verts.size())
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_INDEX] = idx
	return a
