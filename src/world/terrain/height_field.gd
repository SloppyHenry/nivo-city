class_name HeightField
extends GroundHeight
## The map's own pixel height grid: height, water and ground type per cell.
## Unchanged, everything is 0 (flat, meadow, no water): that is Neontal today.
## Heights in meters above the street level, linear between the cell centers.

## Ground types (index in the ground field).
enum Soil { WIESE, FELD, WALD, OEDLAND }
const SOIL_NAMES: Array[String] = ["Wiese", "Feld", "Wald", "Ödland"]
## Zellkante in m.
const CELL := 8.0
## Cells per tile edge (rebuild and mesh per tile): 32 × 8 m = 256 m.
const TILE := 32
const MIN_HEIGHT := -8.0
const MAX_HEIGHT := 300.0
## Global sea level, same as [constant TerrainTileMesher.WATER_LEVEL] (kept here so the grid
## does not depend on the mesh classes).
const SEA_LEVEL := -0.4

var origin := Vector2.ZERO
var cols := 0
var rows := 0
var cell := CELL
var heights := PackedFloat32Array()
var water := PackedByteArray()
var soil := PackedByteArray()
## Rivers and lakes as objects of their own ([WaterSet]).
var waters := WaterSet.new()
## Changed tiles since the last [method take_dirty].
var dirty: Dictionary = {}


## Empty (flat) grid over [area].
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


## Cell that contains (x, z).
func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x - origin.x) / cell), floori((z - origin.y) / cell))


func center_of(ix: int, iz: int) -> Vector2:
	return origin + (Vector2(ix, iz) + Vector2(0.5, 0.5)) * cell


## Height at (x, z): bilinear between the cell centers, outside the map the edge value.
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


## true over sea, canal and painted water cells, rivers and lakes.
func is_water_at(x: float, z: float) -> bool:
	var c := cell_of(x, z)
	return water[idx(c.x, c.y)] != 0 or not is_nan(waters.level_at(self, x, z))


## Ground height at (x, z) as the fine terrain mesh shows it: with river beds carved in
## (bridges and clearances over rivers ask here; [method height_at] is the natural ground).
func bed_height_at(x: float, z: float) -> float:
	return WaterBed.carve(self, PackedFloat32Array([height_at(x, z)]), 1, Vector2(x, z), 1.0)[0]


## Height of the water surface at (x, z): river or lake level, the global sea level over
## water cells; NAN on dry land.
func water_height_at(x: float, z: float) -> float:
	var lv := waters.level_at(self, x, z)
	if not is_nan(lv):
		return lv
	var c := cell_of(x, z)
	if water[idx(c.x, c.y)] != 0 or height_at(x, z) < SEA_LEVEL:
		return SEA_LEVEL
	return NAN


func soil_at(x: float, z: float) -> int:
	var c := cell_of(x, z)
	return soil[idx(c.x, c.y)]


## true as long as nothing was painted or generated.
func is_flat() -> bool:
	if not waters.is_empty() or not waters.harbours.is_empty():
		return false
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


## Mark the tile of cell (ix, iz) as changed.
func mark(ix: int, iz: int) -> void:
	dirty[Vector2i(floori(float(ix) / TILE), floori(float(iz) / TILE))] = true


## Mark a cell range as changed.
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


## World rectangle of tile [t].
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
	waters = o.waters.duplicate_set()


## Tiles touching the rectangle [area] (with a one-cell margin).
func tiles_in(area: Rect2) -> Array:
	var out := []
	var n := tile_count()
	for z: int in n.y:
		for x: int in n.x:
			if tile_rect(Vector2i(x, z)).grow(cell).intersects(area):
				out.append(Vector2i(x, z))
	return out


## Whether tile [param t] has painted sea or canal cells.
func has_sea(t: Vector2i) -> bool:
	for z: int in range(t.y * TILE, mini((t.y + 1) * TILE, rows)):
		var row := water.slice(z * cols + t.x * TILE, z * cols + mini((t.x + 1) * TILE, cols))
		if row.count(0) < row.size():
			return true
	return false


## Tiles whose ground or water differs from [param old]; all if the grids do not match.
func tiles_unlike(old: HeightField) -> Array:
	var n := tile_count()
	var same := old.cols == cols and old.rows == rows and old.origin == origin and old.cell == cell
	same = same and waters.harbours.encode() == old.waters.harbours.encode()
	var ground := heights != old.heights or water != old.water or soil != old.soil
	var wet := waters.boxes_unlike(old.waters)
	var out: Array = []
	for z: int in n.y:
		for x: int in n.x:
			var t := Vector2i(x, z)
			var near := tile_rect(t).grow(cell)
			if (
				not same
				or wet.any(func(r: Rect2) -> bool: return r.intersects(near))
				or (ground and not _tile_like(old, t))
			):
				out.append(t)
	return out


## Whether the cells of tile [param t] and one more all around are as in [param old].
func _tile_like(old: HeightField, t: Vector2i) -> bool:
	var x0 := maxi(t.x * TILE - 1, 0)
	var x1 := mini((t.x + 1) * TILE + 1, cols)
	for z: int in range(maxi(t.y * TILE - 1, 0), mini((t.y + 1) * TILE + 1, rows)):
		var a := z * cols + x0
		var b := z * cols + x1
		if (
			heights.slice(a, b) != old.heights.slice(a, b)
			or water.slice(a, b) != old.water.slice(a, b)
			or soil.slice(a, b) != old.soil.slice(a, b)
		):
			return false
	return true


## Rectangle (cell centers) in which [param old] differs in heights;
## size (-1, -1) if equal.
func diff_box(old: PackedFloat32Array) -> Rect2:
	if heights == old:
		return Rect2(Vector2.ZERO, Vector2(-1, -1))
	var box := Rect2(Vector2.ZERO, Vector2(-1, -1))
	var first := true
	for i: int in old.size():
		if old[i] != heights[i]:
			var p := center_of(i % cols, i / cols)
			box = Rect2(p, Vector2.ZERO) if first else box.expand(p)
			first = false
	return box
