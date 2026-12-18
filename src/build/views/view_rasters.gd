class_name ViewRasters
extends RefCounted
## Cell rasters of the editor views from [code]TerrainViewsNative[/code] (Rust); without the
## extension slope and the water mask fall back to GDScript, the flow view stays empty.

const NATIVE := &"TerrainViewsNative"


static func native() -> bool:
	return ClassDB.class_exists(NATIVE)


## Slope stage per cell of [param r] (bytes 0…3, row by row).
static func slope(f: HeightField, r: Rect2i) -> PackedByteArray:
	var limits := PackedFloat32Array(ViewCatalog.SLOPE_LIMITS)
	if native():
		return ClassDB.class_call_static(
			NATIVE, &"slope_stages", f.heights, Vector2i(f.cols, f.rows), f.cell, r, limits
		)
	var out := PackedByteArray()
	for iz: int in range(r.position.y, r.end.y):
		for ix: int in range(r.position.x, r.end.x):
			var p := f.center_of(ix, iz)
			var dx := f.height_at(p.x + f.cell, p.y) - f.height_at(p.x - f.cell, p.y)
			var dz := f.height_at(p.x, p.y + f.cell) - f.height_at(p.x, p.y - f.cell)
			var g := Vector2(dx, dz).length() / (2.0 * f.cell)
			var s := 0
			for l: float in limits:
				s += int(g >= l)
			out.append(s)
	return out


## Water flow, four bytes per cell ([code]TerrainViewsNative.flow[/code]); empty without Rust.
static func flow(f: HeightField, wet: PackedByteArray) -> PackedByteArray:
	if not native():
		return PackedByteArray()
	return ClassDB.class_call_static(
		NATIVE, &"flow", f.heights, Vector2i(f.cols, f.rows), wet, ViewCatalog.SINK_MAX
	)


## Water cells: sea, canal, painted water, ground below the sea level, lakes and rivers.
static func wet(f: HeightField) -> PackedByteArray:
	var out: PackedByteArray
	if native():
		out = ClassDB.class_call_static(
			NATIVE, &"wet_mask", f.heights, f.water, HeightField.SEA_LEVEL
		)
	else:
		out = PackedByteArray()
		out.resize(f.heights.size())
		for i: int in f.heights.size():
			out[i] = int(f.water[i] != 0 or f.heights[i] < HeightField.SEA_LEVEL)
	for l: Dictionary in f.waters.lakes:
		for ci: int in l.get("zellen", PackedInt32Array()):
			if ci >= 0 and ci < out.size():
				out[ci] = 1
	for i: int in f.waters.rivers.size():
		_river(f, i, out)
	return out


## Cells whose center lies inside river [param i] (between its banks).
static func _river(f: HeightField, i: int, out: PackedByteArray) -> void:
	var box := f.waters.river_box(i)
	var a := f.cell_of(box.position.x, box.position.y)
	var b := f.cell_of(box.end.x, box.end.y)
	for iz: int in range(maxi(a.y, 0), mini(b.y + 1, f.rows)):
		for ix: int in range(maxi(a.x, 0), mini(b.x + 1, f.cols)):
			var n := WaterBed.near(f.waters.rivers[i], f.center_of(ix, iz))
			if not n.is_empty() and n[0] <= n[1]:
				out[f.idx(ix, iz)] = 1


## Height numbers on the strong lines inside [param r]: x, z (world), level, angle each.
static func labels(f: HeightField, r: Rect2i, spacing: int) -> PackedFloat32Array:
	if not native():
		return PackedFloat32Array()
	var raw: PackedFloat32Array = ClassDB.class_call_static(
		NATIVE,
		&"contour_labels",
		f.heights,
		Vector2i(f.cols, f.rows),
		r,
		ViewCatalog.MAJOR,
		spacing
	)
	for k: int in range(0, raw.size(), 4):
		raw[k] = f.origin.x + (raw[k] + 0.5) * f.cell
		raw[k + 1] = f.origin.y + (raw[k + 1] + 0.5) * f.cell
	return raw


## Raster of polygon ids + 1 (0 outside) over [param rect] with [param cell] m texels.
static func polygons(
	polys: Array[PackedVector2Array], ids: PackedInt32Array, rect: Rect2, cell: float
) -> PackedByteArray:
	var size := Vector2i(ceili(rect.size.x / cell), ceili(rect.size.y / cell))
	if native():
		return ClassDB.class_call_static(
			NATIVE, &"fill_polygons", polys, ids, size, rect.position, cell
		)
	var out := PackedByteArray()
	out.resize(size.x * size.y)
	for k: int in polys.size():
		for iz: int in size.y:
			for ix: int in size.x:
				var p := rect.position + (Vector2(ix, iz) + Vector2(0.5, 0.5)) * cell
				if Geometry2D.is_point_in_polygon(p, polys[k]):
					out[iz * size.x + ix] = ids[k] + 1
	return out


## Changed cells between [param old] and [param now] (size 0 if equal).
static func changed(old: PackedFloat32Array, now: PackedFloat32Array, cols: int) -> Rect2i:
	if old.size() != now.size():
		return Rect2i(0, 0, cols, now.size() / maxi(cols, 1))
	if native():
		return ClassDB.class_call_static(NATIVE, &"diff_rect", old, now, cols)
	return Rect2i(0, 0, cols, now.size() / maxi(cols, 1)) if old != now else Rect2i()
