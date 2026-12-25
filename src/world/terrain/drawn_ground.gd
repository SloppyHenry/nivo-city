class_name DrawnGround
extends RefCounted
## Height of the terrain as [TerrainView] draws it, with the cuts and embankments of the streets
## ([ConformedHeight]). The [HeightField] only knows the natural hill, so what is planted by its
## height hangs in the air over a cut. Read from the very triangles of the tiles.

## Counts the changes of the drawn terrain (grass then settles anew).
static var version := 0

## Tile -> its mesh points, row by row.
static var _tiles := {}
static var _first := Vector2.ZERO
static var _edge := 1.0


## Mesh points [param verts] of tile [param t] of [param f]; empty = no mesh. Tiles with quays,
## walls or basins are left out: there the mesh is dredged and other parts cover it.
static func set_tile(f: HeightField, t: Vector2i, verts: PackedVector3Array) -> void:
	_first = f.center_of(0, 0)
	_edge = HeightField.TILE * f.cell
	version += 1
	var r := f.tile_rect(t)
	if verts.is_empty() or f.waters.works.touches(r) or f.waters.harbours.touches(r):
		_tiles.erase(t)
	else:
		_tiles[t] = verts


static func clear() -> void:
	_tiles.clear()
	version += 1


## Height of the ground at (x, z), [constant TerrainMesh.SINK] above the drawn triangle like all
## heights of the terrain; NAN where no tile is known.
static func height_at(x: float, z: float) -> float:
	var at := (Vector2(x, z) - _first) / _edge
	var t := Vector2i(at.floor())
	if not _tiles.has(t):
		return NAN
	var verts: PackedVector3Array = _tiles[t]
	var side := roundi(sqrt(float(verts.size())))
	var p := (at - Vector2(t)) * (side - 1)
	var j := clampi(int(p.x), 0, side - 2)
	var k := clampi(int(p.y), 0, side - 2)
	var u := p.x - j
	var v := p.y - k
	var i := k * side + j
	var b := verts[i + 1].y
	var c := verts[i + side].y
	# The diagonal runs as in TerrainTileMesher.indices.
	if u + v <= 1.0:
		var a := verts[i].y
		return a + u * (b - a) + v * (c - a) + TerrainMesh.SINK
	var d := verts[i + side + 1].y
	return d + (1.0 - u) * (c - d) + (1.0 - v) * (b - d) + TerrainMesh.SINK
