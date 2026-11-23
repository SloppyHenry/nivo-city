class_name HeightField
extends GroundHeight
## Eigenes Pixel-Höhengitter der Karte (B5): Höhe, Wasser und Bodenart je Zelle.
## Ohne Änderung ist alles 0 (flach, Wiese, kein Wasser): das ist Neontal heute.
## Höhen in Metern über der Straßenebene, linear zwischen den Zellmitten.

## Bodenarten (Index im Bodenfeld).
enum Soil { WIESE, FELD, WALD, OEDLAND }
const SOIL_NAMES: Array[String] = ["Wiese", "Feld", "Wald", "Ödland"]
## Zellkante in m.
const CELL := 8.0
## Zellen je Kachelkante (Neubau und Mesh je Kachel): 32 × 8 m = 256 m.
const TILE := 32
const MIN_HEIGHT := -8.0
const MAX_HEIGHT := 300.0

var origin := Vector2.ZERO
var cols := 0
var rows := 0
var cell := CELL
var heights := PackedFloat32Array()
var water := PackedByteArray()
var soil := PackedByteArray()
## Geänderte Kacheln seit dem letzten [method take_dirty].
var dirty: Dictionary = {}


## Leeres (flaches) Gitter über [area].
static func create(area: Rect2, cell_size: float = CELL) -> HeightField:
	var f := HeightField.new()
	f.cell = cell_size
	f.origin = area.position
	f.cols = maxi(2, ceili(area.size.x / cell_size))
	f.rows = maxi(2, ceili(area.size.y / cell_size))
	f.heights.resize(f.cols * f.rows)
	f.water.resize(f.cols * f.rows)
	f.soil.resize(f.cols * f.rows)
	return f


func area() -> Rect2:
	return Rect2(origin, Vector2(cols, rows) * cell)


func idx(ix: int, iz: int) -> int:
	return clampi(iz, 0, rows - 1) * cols + clampi(ix, 0, cols - 1)


## Zelle, in der (x, z) liegt.
func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x - origin.x) / cell), floori((z - origin.y) / cell))


func center_of(ix: int, iz: int) -> Vector2:
	return origin + (Vector2(ix, iz) + Vector2(0.5, 0.5)) * cell


## Höhe an (x, z): bilinear zwischen den Zellmitten, außerhalb der Karte der Randwert.
func height_at(x: float, z: float) -> float:
	var fx := (x - origin.x) / cell - 0.5
	var fz := (z - origin.y) / cell - 0.5
	var ix := floori(fx)
	var iz := floori(fz)
	var tx := fx - ix
	var tz := fz - iz
	var a := lerpf(heights[idx(ix, iz)], heights[idx(ix + 1, iz)], tx)
	var b := lerpf(heights[idx(ix, iz + 1)], heights[idx(ix + 1, iz + 1)], tx)
	return lerpf(a, b, tz)


func is_water_at(x: float, z: float) -> bool:
	var c := cell_of(x, z)
	return water[idx(c.x, c.y)] != 0


func soil_at(x: float, z: float) -> int:
	var c := cell_of(x, z)
	return soil[idx(c.x, c.y)]


## true, solange nichts gemalt oder erzeugt wurde.
func is_flat() -> bool:
	for v: float in heights:
		if v != 0.0:
			return false
	for v: int in water:
		if v != 0:
			return false
	for v: int in soil:
		if v != 0:
			return false
	return true


## Kachel der Zelle (ix, iz) als geändert merken.
func mark(ix: int, iz: int) -> void:
	dirty[Vector2i(floori(float(ix) / TILE), floori(float(iz) / TILE))] = true


## Zellbereich als geändert merken.
func mark_range(r: Rect2i) -> void:
	for tz: int in range(floori(float(r.position.y) / TILE), floori(float(r.end.y - 1) / TILE) + 1):
		for tx: int in range(
			floori(float(r.position.x) / TILE), floori(float(r.end.x - 1) / TILE) + 1
		):
			dirty[Vector2i(tx, tz)] = true


func take_dirty() -> Array:
	var out := dirty.keys()
	dirty.clear()
	return out


func tile_count() -> Vector2i:
	return Vector2i(ceili(float(cols) / TILE), ceili(float(rows) / TILE))


## Weltrechteck der Kachel [t].
func tile_rect(t: Vector2i) -> Rect2:
	return Rect2(origin + Vector2(t) * TILE * cell, Vector2.ONE * TILE * cell)


func copy_from(o: HeightField) -> void:
	origin = o.origin
	cols = o.cols
	rows = o.rows
	cell = o.cell
	heights = o.heights.duplicate()
	water = o.water.duplicate()
	soil = o.soil.duplicate()


## Kacheln, die das Rechteck [area] berühren (mit einer Zelle Rand).
func tiles_in(area: Rect2) -> Array:
	var out := []
	var n := tile_count()
	for z: int in n.y:
		for x: int in n.x:
			if tile_rect(Vector2i(x, z)).grow(cell).intersects(area):
				out.append(Vector2i(x, z))
	return out


## Rechteck (Zellmitten), in dem sich [param old] von den Höhen unterscheidet;
## Größe (-1, -1), wenn gleich.
func diff_box(old: PackedFloat32Array) -> Rect2:
	var box := Rect2(Vector2.ZERO, Vector2(-1, -1))
	var first := true
	for i: int in old.size():
		if old[i] != heights[i]:
			var p := center_of(i % cols, i / cols)
			box = Rect2(p, Vector2.ZERO) if first else box.expand(p)
			first = false
	return box
