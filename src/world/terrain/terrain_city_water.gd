class_name TerrainCityWater
extends RefCounted
## Terrain tiles under the city water of the world map: the height field does not know the city
## rivers and lakes, so a painted tile would lie flat across them just below the opaque water
## surface (seen from below as a plate). Display only, on the main thread after a tile was
## built: points whose grid neighbours all lie in city water go down below the city bed
## ([CityBed] draws the bed there). Height field, collision and streets stay as they are.

## Below the city bed, so the two never flicker.
const RESERVE := 0.15

static var _seen := -1


## true once after city water came or changed (tiles built before must be built again).
static func changed() -> bool:
	if _seen == WaterQuery.city_version:
		return false
	_seen = WaterQuery.city_version
	return WaterQuery.has_city_water()


## Tile [param arrays] ([TerrainTileMesher.build]) with the points under city water lowered;
## the same arrays unchanged without city water.
static func apply(f: HeightField, arrays: Array) -> Array:
	if arrays.is_empty() or not WaterQuery.has_city_water():
		return arrays
	var verts: PackedVector3Array = arrays[0]
	var side := roundi(sqrt(float(verts.size())))
	# Beds on a grid one point wider than the tile: a point on the shared edge of two tiles
	# sees the same neighbours in both, so their edges keep the same heights.
	var beds := _city_beds(f, verts, side)
	if beds.is_empty():
		return arrays
	var out_v := verts.duplicate()
	var norms: PackedVector3Array = (arrays[1] as PackedVector3Array).duplicate()
	for i: int in verts.size():
		var c := (i / side + 1) * (side + 2) + i % side + 1
		if not _all_wet(beds, c, side + 2):
			continue
		out_v[i].y = minf(verts[i].y, beds[c] - RESERVE)
		norms[i] = Vector3.UP
	var out := arrays.duplicate()
	out[0] = out_v
	out[1] = norms
	return out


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
	var s := WaterQuery.at_many(pts)
	var beds := PackedFloat32Array()
	beds.resize(pts.size())
	var any := false
	for i: int in pts.size():
		var ws := WaterSample.from_packed(s, i * WaterQuery.STRIDE)
		var city := ws.wet() and absf(ws.level - WorldGround.Y_WATER) < 0.001
		city = city and not _map_water(f, pts[i])
		beds[i] = ws.bed if city else NAN
		any = any or city
	return beds if any else PackedFloat32Array()


## Map water at [param p]; points beside the grid never are (the lake index keys -1).
static func _map_water(f: HeightField, p: Vector2) -> bool:
	var c := f.cell_of(p.x, p.y)
	if c.x < 0 or c.y < 0 or c.x >= f.cols or c.y >= f.rows:
		return false
	return f.is_water_at(p.x, p.y)


## Point [param i] and its four grid neighbours all lie in city water (grid [param side] wide).
static func _all_wet(beds: PackedFloat32Array, i: int, side: int) -> bool:
	if is_nan(beds[i]):
		return false
	var j := i % side
	var k := i / side
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var x := j + d.x
		var z := k + d.y
		if x >= 0 and x < side and z >= 0 and z < side and is_nan(beds[z * side + x]):
			return false
	return true
