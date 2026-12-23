class_name GroundTiles
extends RefCounted
## Splits the city ground so only the parts near deep water use the ground shader that cuts
## holes ([code]discard[/code] keeps the GPU from skipping hidden pixels early, so it costs
## frame time everywhere it is used). [param holes] is [method CityBed.mask].

## Cells of the hole mask per tile side (64 m with 2 m cells).
const PER := 32


## Tile grid (as in [param holes]) with the tiles under the "blocks" of the map mask
## [param cut] ([method GroundCut.mask]) marked as well; grows if the map is larger.
static func merged(holes: Dictionary, cut: Dictionary) -> Dictionary:
	if cut.is_empty():
		return holes
	var tile := float(holes.get("tile", PER * CityBed.MASK_CELL))
	var old := int(holes.get("tile_cols", 0))
	var area := Rect2(cut["origin"], cut["size"])
	var far := maxf(
		area.position.abs()[area.position.abs().max_axis_index()], maxf(area.end.x, area.end.y)
	)
	var cols := maxi(old, ceili(far / tile) * 2)
	var shift := (cols - old) / 2
	var flags := PackedByteArray()
	flags.resize(cols * cols)
	for i: int in old * old:
		flags[(i / old + shift) * cols + i % old + shift] = holes["tiles"][i]
	var origin := Vector2.ONE * -0.5 * cols * tile
	for b: Rect2 in cut["blocks"]:
		var lo := ((b.position - origin) / tile).floor()
		var hi := ((b.end - origin) / tile).ceil()
		for z: int in range(int(lo.y), mini(int(hi.y), cols)):
			for x: int in range(int(lo.x), mini(int(hi.x), cols)):
				flags[z * cols + x] = 1
	return {
		"origin": origin,
		"size": Vector2.ONE * cols * tile,
		"tile": tile,
		"tile_cols": cols,
		"tiles": flags
	}


## Base plane of edge [param size] at [param y]: [plain triangles, triangles with holes].
static func base(size: float, y: float, holes: Dictionary) -> Array[PackedVector3Array]:
	var plain := PackedVector3Array()
	var cut := PackedVector3Array()
	var half := size * 0.5
	if holes.is_empty():
		_quad(plain, Rect2(-half, -half, size, size), y)
		return [plain, cut]
	var area := Rect2(holes["origin"], holes["size"])
	var tile := float(holes["tile"])
	var cols := int(holes["tile_cols"])
	var flags: PackedByteArray = holes["tiles"]
	for i: int in flags.size():
		var r := Rect2(area.position + Vector2(i % cols, i / cols) * tile, Vector2(tile, tile))
		_quad(cut if flags[i] != 0 else plain, r.intersection(area), y)
	# The rest of the plane around the masked square.
	var outer := Rect2(-half, -half, size, size)
	_quad(plain, Rect2(outer.position, Vector2(size, area.position.y + half)), y)
	_quad(plain, Rect2(Vector2(-half, area.end.y), Vector2(size, half - area.end.y)), y)
	_quad(
		plain,
		Rect2(Vector2(-half, area.position.y), Vector2(area.position.x + half, area.size.y)),
		y
	)
	_quad(
		plain,
		Rect2(Vector2(area.end.x, area.position.y), Vector2(half - area.end.x, area.size.y)),
		y
	)
	return [plain, cut]


## Triangles [param tris] split into [far from holes, near holes].
static func split(tris: PackedVector3Array, holes: Dictionary) -> Array[PackedVector3Array]:
	if holes.is_empty():
		return [tris, PackedVector3Array()]
	var far := PackedVector3Array()
	var near := PackedVector3Array()
	for i: int in range(0, tris.size(), 3):
		var t := tris.slice(i, i + 3)
		if touches(t, holes):
			near.append_array(t)
		else:
			far.append_array(t)
	return [far, near]


## true if [param tris] (xz bounds) reach a tile with holes.
static func touches(tris: PackedVector3Array, holes: Dictionary) -> bool:
	if holes.is_empty() or tris.is_empty():
		return false
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p: Vector3 in tris:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	var area := Rect2(holes["origin"], holes["size"])
	var tile := float(holes["tile"])
	var cols := int(holes["tile_cols"])
	var flags: PackedByteArray = holes["tiles"]
	var a := ((lo - area.position) / tile).floor()
	var b := ((hi - area.position) / tile).floor()
	for ty: int in range(maxi(int(a.y), 0), mini(int(b.y), flags.size() / cols - 1) + 1):
		for tx: int in range(maxi(int(a.x), 0), mini(int(b.x), cols - 1) + 1):
			if flags[ty * cols + tx] != 0:
				return true
	return false


static func _quad(out: PackedVector3Array, r: Rect2, y: float) -> void:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	var a := Vector3(r.position.x, y, r.position.y)
	var b := Vector3(r.end.x, y, r.position.y)
	var c := Vector3(r.end.x, y, r.end.y)
	var d := Vector3(r.position.x, y, r.end.y)
	out.append_array(PackedVector3Array([a, b, c, a, c, d]))
