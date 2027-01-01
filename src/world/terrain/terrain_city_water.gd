class_name TerrainCityWater
extends RefCounted
## Terrain tiles under the city water of the world map: the height field does not know the city
## rivers and lakes, so a painted tile would lie flat across them just below the opaque water
## surface (seen from below as a plate). Display only, on the main thread after a tile was
## built: every point in city water goes down below the city bed
## ([CityBed] draws the bed there), and the last dry points before it move to the shore line, so
## the bank follows the river instead of the grid. Height field, collision and streets stay.

## Below the city bed, so the two never flicker.
const RESERVE := 0.15
## Points in the water go down at least this far below its surface: in the shallows the bank
## would otherwise come out of the water only metres away from the shore line.
const DIVE := 4.0
## Ground higher than this above the water is a slope of its own (a hill over a covered river,
## a steep bank) and keeps its points.
const FLAT_BANK := 1.5
## Steps to the neighbours a point shares a triangle edge with ([method TerrainTileMesher.indices]).
const EDGES: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, -1),
	Vector2i(-1, 1)
]
## Halvings of an edge to find the shore on it (8 m / 2^7 = 6 cm).
const HALVINGS := 7

static var _seen := -1


## true once after city water came or changed (tiles built before must be built again).
static func changed() -> bool:
	if _seen == WaterQuery.city_version:
		return false
	_seen = WaterQuery.city_version
	return WaterQuery.has_city_water()


## Tile [param arrays] ([TerrainTileMesher.build]) with the points under city water lowered,
## those right behind a quay too (else a slanted triangle would stand in the water);
## the same arrays unchanged without city water.
static func apply(f: HeightField, arrays: Array) -> Array:
	if arrays.is_empty() or not WaterQuery.has_city_water():
		return arrays
	var verts: PackedVector3Array = arrays[0]
	var side := roundi(sqrt(float(verts.size())))
	# Every wet point goes down, also at the shore: a slanted shore would otherwise keep
	# a plate in the shallows whose edge jumps by a cell (the shore strip covers the slope).
	var beds := _city_beds(f, verts, side)
	if beds.is_empty():
		return arrays
	var harbours := f.waters.harbours
	var last := verts[verts.size() - 1] - verts[0]
	var port := harbours.touches(Rect2(verts[0].x, verts[0].z, last.x, last.z).grow(1.0))
	var out_v := verts.duplicate()
	var norms: PackedVector3Array = (arrays[1] as PackedVector3Array).duplicate()
	for i: int in verts.size():
		var c := (i / side + 1) * (side + 2) + i % side + 1
		var bed := beds[c]
		if port:
			var depth := harbours.depth_near(Vector2(verts[i].x, verts[i].z))
			if not is_nan(depth):
				bed = WorldGround.Y_WATER - depth
		if is_nan(bed):
			continue
		out_v[i].y = minf(verts[i].y, minf(bed - RESERVE, WorldGround.Y_WATER - DIVE))
		norms[i] = Vector3.UP
	_to_shore(f, verts, out_v, beds, side)
	var out := arrays.duplicate()
	out[0] = out_v
	out[1] = norms
	return out


## Moves every dry point of [param out] with a neighbour in the water to the nearest place where
## one of its edges meets the shore, on the ground as it slopes there. Basins keep their quay.
static func _to_shore(
	f: HeightField,
	verts: PackedVector3Array,
	out: PackedVector3Array,
	beds: PackedFloat32Array,
	side: int
) -> void:
	var step := verts[1].x - verts[0].x
	var who := PackedInt32Array()
	var ways: Array[Vector2] = []
	for i: int in verts.size():
		var c := (i / side + 1) * (side + 2) + i % side + 1
		var at := Vector2(verts[i].x, verts[i].z)
		if not is_nan(beds[c]) or verts[i].y > WorldGround.Y_WATER + FLAT_BANK:
			continue
		if not is_nan(f.waters.harbours.depth_near(at)):
			continue
		for e: Vector2i in EDGES:
			if not is_nan(beds[c + e.y * (side + 2) + e.x]):
				who.append(i)
				ways.append(Vector2(e) * step)
	var parts := _shore_on(verts, who, ways)
	var best := {}
	for k: int in who.size():
		var way := ways[k] * parts[k]
		if way.length() < (best.get(who[k], Vector2(INF, 0.0)) as Vector2).length():
			best[who[k]] = way
	for i: int in best:
		var v := verts[i]
		var p := Vector2(v.x, v.z) + (best[i] as Vector2)
		out[i] = Vector3(p.x, v.y + f.height_at(p.x, p.y) - f.height_at(v.x, v.z), p.y)


## Part (0…1) of every way [param ways] from point [param who] at which the city water begins.
static func _shore_on(
	verts: PackedVector3Array, who: PackedInt32Array, ways: Array[Vector2]
) -> PackedFloat32Array:
	var parts := PackedFloat32Array()
	parts.resize(who.size())
	var pts := PackedVector2Array()
	pts.resize(who.size())
	var half := 0.5
	for turn: int in HALVINGS:
		for k: int in who.size():
			var v := verts[who[k]]
			pts[k] = Vector2(v.x, v.z) + ways[k] * (parts[k] + half)
		var beds := WaterQuery.city_beds(WaterQuery.at_many(pts))
		for k: int in who.size():
			if beds.is_empty() or is_nan(beds[k]):
				parts[k] += half
		half *= 0.5
	return parts


## Bed height in city water (NAN elsewhere) on the tile grid widened by one point on every
## side ((side + 2)² values); empty if no point is in it.
static func _city_beds(f: HeightField, verts: PackedVector3Array, side: int) -> PackedFloat32Array:
	var step := verts[1].x - verts[0].x
	var w := side + 2
	var corner := Vector2(verts[0].x - step, verts[0].z - step)
	var pts := PackedVector2Array()
	pts.resize(w * w)
	for i: int in pts.size():
		pts[i] = corner + Vector2(i % w, i / w) * step
	var beds := WaterQuery.city_beds(WaterQuery.at_many(pts))
	var any := false
	for i: int in beds.size():
		if is_nan(beds[i]):
			continue
		if _map_water(f, pts[i]):
			beds[i] = NAN
		else:
			any = true
	return beds if any else PackedFloat32Array()


## Map water at [param p]; points beside the grid never are (the lake index keys -1).
static func _map_water(f: HeightField, p: Vector2) -> bool:
	var c := f.cell_of(p.x, p.y)
	if c.x < 0 or c.y < 0 or c.x >= f.cols or c.y >= f.rows:
		return false
	return f.is_water_at(p.x, p.y)
