class_name TerrainTileMesher
extends RefCounted
## Gitternetz einer Geländekachel ([constant HeightField.TILE] Zellen) als Mesh-Felder.
## Grob: ein Eckpunkt je Zellmitte (schnell, Sofortbild). Fein: [param sub]-fache Teilung
## mit beliebiger Höhenfunktion (z. B. [ConformedHeight] mit Böschungen), im Hintergrund.
## Das Gitter liegt [constant TerrainMesh.SINK] unter dem Gelände; Wasser liegt auf Wasserhöhe.

## Höhe, unter der ein Punkt Wasser ist; die Wasserfläche liegt darauf.
const WATER_LEVEL := -0.4

## Richtung zur Sonne für die Einfärbung (die Kachel ist unbeleuchtet, Relief kommt aus der Farbe).
const SUN := Vector3(-0.35, 0.8, -0.3)

static var _index_cache := {}


## true, wenn die Kachel [t] samt Rand nichts Gemaltes enthält (kein Mesh nötig).
static func is_flat(f: HeightField, t: Vector2i) -> bool:
	var x0 := t.x * HeightField.TILE
	var z0 := t.y * HeightField.TILE
	for iz: int in range(z0, mini(z0 + HeightField.TILE + 2, f.rows)):
		var row := iz * f.cols
		for ix: int in range(x0, mini(x0 + HeightField.TILE + 2, f.cols)):
			if f.heights[row + ix] != 0.0 or f.water[row + ix] != 0 or f.soil[row + ix] != 0:
				return false
	return true


## Felder für Kachel [t]: [param sub] = 1 grob (Zellmitten), sonst fein mit [param ground].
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
	return _arrays(f, hs, w, step, start, sub)


static func _arrays(
	f: HeightField, hs: PackedFloat32Array, w: int, step: float, start: Vector2, sub: int
) -> Array:
	var n := w - 3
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
			var wet := f.water[ci] != 0 or h < WATER_LEVEL
			verts[at] = Vector3(
				start.x + j * step,
				(WATER_LEVEL if wet else h) - TerrainMesh.SINK,
				start.y + k * step
			)
			norms[at] = Vector3.UP if wet else Vector3(-dx, 1.0, -dz).normalized()
			cols[at] = _color(f.soil[ci], wet, h, norms[at])
			at += 1
	return [verts, norms, cols, indices(n)]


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
	# Alpha = Steilheit 0..1 (Böschungen ab ≈ 25°); der Shader färbt und schraffiert sie.
	return Color(c.r * shade, c.g * shade, c.b * shade, smoothstep(0.06, 0.2, 1.0 - n.y))


## Dreiecksindizes eines (n+1)²-Gitters (geteilt für alle Kacheln gleicher Größe).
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
