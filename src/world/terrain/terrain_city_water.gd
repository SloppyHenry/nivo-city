class_name TerrainCityWater
extends RefCounted
## Terrain tiles under the city water of the world map: the height field does not know the city
## rivers and lakes, so a painted tile would lie flat across them just below the opaque water
## surface (seen from below as a plate). Display only, on the main thread after a tile was
## built: every point in city water goes down below the city bed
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
		out_v[i].y = minf(verts[i].y, bed - RESERVE)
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
