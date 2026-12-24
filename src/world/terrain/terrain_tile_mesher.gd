class_name TerrainTileMesher
extends RefCounted
## Grid mesh of a terrain tile ([constant HeightField.TILE] cells) as mesh arrays.
## Coarse: one vertex per cell center (fast, instant image). Fine: [param sub]-fold subdivision
## with any height function (e.g. [ConformedHeight] with slopes), in the background.
## The grid lies [constant TerrainMesh.SINK] below the terrain. The sea and painted water are
## part of the mesh, flat at [constant WATER_LEVEL]; below rivers, lakes and basins, which have
## a surface of their own, the mesh shows the real bed (same rules as [WaterQuery]).

## Height below which a point is sea; the sea surface lies on it.
const WATER_LEVEL := -0.4

## Ground below map water drawn lower than this needs an opening in the layers of
## [WorldGround] (with a little reserve).
const CUT_BELOW := WorldGround.Y_LAND + TerrainMesh.SINK + 0.02
## Kinds of mesh points ([method _kinds]).
const SEA := 1
const DEEP := 2

## Direction to the sun for the coloring (the tile is unlit, relief comes from the color).
const SUN := Vector3(-0.35, 0.8, -0.3)

static var _index_cache := {}


## true if tile [t] including its margin contains nothing painted (no mesh needed).
static func is_flat(f: HeightField, t: Vector2i) -> bool:
	if f.waters.touches(f.tile_rect(t)) or f.waters.harbours.touches(f.tile_rect(t)):
		return false
	var x0 := t.x * HeightField.TILE
	var z0 := t.y * HeightField.TILE
	for iz: int in range(z0, mini(z0 + HeightField.TILE + 2, f.rows)):
		var row := iz * f.cols
		for ix: int in range(x0, mini(x0 + HeightField.TILE + 2, f.cols)):
			if f.heights[row + ix] != 0.0 or f.water[row + ix] != 0 or f.soil[row + ix] != 0:
				return false
	return true


## [vertices, normals, colors, indices, squares to open in [WorldGround] (see [GroundCut])].
## Arrays for tile [t]: [param sub] = 1 coarse (cell centers), otherwise fine with [param ground].
static func build(f: HeightField, t: Vector2i, sub: int, ground: GroundHeight) -> Array:
	var n := HeightField.TILE * sub
	var step := f.cell / float(sub)
	var start := f.center_of(t.x * HeightField.TILE, t.y * HeightField.TILE)
	var w := n + 3
	var hs := PackedFloat32Array()
	hs.resize(w * w)
	for k: int in w:
		for j: int in w:
			var x := start.x + (j - 1) * step
			var z := start.y + (k - 1) * step
			hs[k * w + j] = (
				f.heights[f.idx(t.x * HeightField.TILE + j - 1, t.y * HeightField.TILE + k - 1)]
				if sub == 1
				else ground.height_at(x, z)
			)
	var natural := hs
	if sub > 1:
		hs = WaterBed.carve(f, hs, w, start - Vector2(step, step), step)
	return _arrays(f, hs, natural, step, start, sub)


## Heights [param hs] with everything carved, [param natural] before that.
static func _arrays(
	f: HeightField,
	hs: PackedFloat32Array,
	natural: PackedFloat32Array,
	step: float,
	start: Vector2,
	sub: int
) -> Array:
	var n := HeightField.TILE * sub
	var w := n + 3
	var kinds := _kinds(f, hs, natural, step, start, sub)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var cnt := (n + 1) * (n + 1)
	verts.resize(cnt)
	norms.resize(cnt)
	cols.resize(cnt)
	var at := 0
	var cell0 := f.cell_of(start.x, start.y)
	for k: int in n + 1:
		for j: int in n + 1:
			var c := (k + 1) * w + j + 1
			var h := hs[c]
			var dx := (hs[c + 1] - hs[c - 1]) / (2.0 * step)
			var dz := (hs[c + w] - hs[c - w]) / (2.0 * step)
			var ci := f.idx(cell0.x + roundi(float(j) / sub), cell0.y + roundi(float(k) / sub))
			var wet := kinds[at] == SEA
			var y := (WATER_LEVEL if wet else h) - TerrainMesh.SINK
			verts[at] = Vector3(start.x + j * step, y, start.y + k * step)
			norms[at] = Vector3.UP if wet else Vector3(-dx, 1.0, -dz).normalized()
			cols[at] = _color(f.soil[ci], wet, h, norms[at])
			at += 1
	var open := _squares(kinds, n) if sub > 1 else PackedByteArray()
	return [verts, norms, cols, indices(n), open]


## Kind of every mesh point: 0 = as the height says, [constant SEA] = flat sea surface,
## [constant DEEP] = bed of map water or a harbour basin below the layers of [WorldGround].
static func _kinds(
	f: HeightField,
	hs: PackedFloat32Array,
	natural: PackedFloat32Array,
	step: float,
	start: Vector2,
	sub: int
) -> PackedByteArray:
	var n := HeightField.TILE * sub
	var bodies := f.waters.touches(Rect2(start, Vector2.ONE * step * n))
	var port := f.waters.harbours.touches(Rect2(start, Vector2.ONE * step * n))
	var cell0 := f.cell_of(start.x, start.y)
	var out := PackedByteArray()
	out.resize((n + 1) * (n + 1))
	for i: int in out.size():
		var j := i % (n + 1)
		var k := i / (n + 1)
		var c := (k + 1) * (n + 3) + j + 1
		var ci := f.idx(cell0.x + roundi(float(j) / sub), cell0.y + roundi(float(k) / sub))
		if port and f.waters.harbours.holds(start + Vector2(j, k) * step):
			out[i] = DEEP
			continue
		var painted := f.water[ci] != 0
		var low := hs[c] < CUT_BELOW
		if not painted and not low:
			continue
		var p := start + Vector2(j, k) * step
		if bodies and _is_bed(f, p.x, p.y, painted, hs[c] < natural[c] - 0.01):
			out[i] = DEEP if low else 0
		elif painted or hs[c] < WATER_LEVEL:
			out[i] = SEA
	return out


## Low or [param painted] point near map water: bed if a river, lake or basin covers it or it
## was [param carved] out of dry land beside one (bank, dredged front of a wall); else sea.
static func _is_bed(f: HeightField, x: float, z: float, painted: bool, carved: bool) -> bool:
	if not is_nan(f.waters.level_at(f, x, z)):
		return true
	return carved and not painted and f.height_at(x, z) >= WATER_LEVEL


## n² grid squares with at least one [constant DEEP] corner; empty if there is none.
static func _squares(kinds: PackedByteArray, n: int) -> PackedByteArray:
	var out := PackedByteArray()
	var i := kinds.find(DEEP)
	if i < 0:
		return out
	out.resize(n * n)
	while i >= 0:
		var k := i / (n + 1)
		var j := i % (n + 1)
		for z: int in range(maxi(k - 1, 0), mini(k, n - 1) + 1):
			for x: int in range(maxi(j - 1, 0), mini(j, n - 1) + 1):
				out[z * n + x] = 1
		i = kinds.find(DEEP, i + 1)
	return out


static func _color(kind: int, wet: bool, h: float, n: Vector3) -> Color:
	if wet:
		return NeonPalette.WATER.lightened(0.25)
	var c := NeonPalette.GRASS
	match kind:
		HeightField.Soil.FELD:
			c = NeonPalette.FIELD
		HeightField.Soil.WALD:
			c = NeonPalette.FOREST
		HeightField.Soil.OEDLAND:
			c = NeonPalette.WASTELAND
	c = c.lightened(clampf(h / 80.0, 0.0, 0.3) + (0.05 if int(floorf(h / 8.0)) % 2 == 0 else 0.0))
	c = c.lerp(NeonPalette.SAND, clampf((1.0 - n.y) * 1.6, 0.0, 0.7))
	var shade := 0.55 + 0.35 * clampf(n.dot(SUN), 0.0, 1.0)
	# Alpha = steepness 0..1 (embankments from ≈ 25°); the shader colors and hatches them.
	return Color(c.r * shade, c.g * shade, c.b * shade, smoothstep(0.06, 0.2, 1.0 - n.y))


## Triangle indices of an (n+1)² grid (shared for all tiles of the same size).
static func indices(n: int) -> PackedInt32Array:
	if _index_cache.has(n):
		return _index_cache[n]
	var out := PackedInt32Array()
	out.resize(n * n * 6)
	var at := 0
	for k: int in n:
		for j: int in n:
			var v := k * (n + 1) + j
			var q := [v, v + n + 1, v + 1, v + 1, v + n + 1, v + n + 2]
			for i: int in 6:
				out[at + i] = q[i]
			at += 6
	_index_cache[n] = out
	return out
