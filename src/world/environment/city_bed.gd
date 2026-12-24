class_name CityBed
extends RefCounted
## Bed of the flat city water ([WorldGround]): a dark ribbon under every river with a gentle
## shore and a deep middle, a sloping strip and a floor under every lake. Heights come from
## [WaterQuery], so what the eye sees is what figure and car stand on. Only near the city
## (the rest lies in the fog), and a mask punches the flat ground open over the deep parts.

## Half edge of the square around the origin that gets a bed and a mask (m).
const REACH := 1600.0
## Mask cell in m (the mask grows by one cell, the ribbon reaches [constant OUTER] beyond).
const MASK_CELL := 2.0
## The ribbon reaches this far beyond the shore at land height, over the grown mask.
const OUTER := 3.5
## Cross-section of a river: offsets from the shore inwards in m (mirrored, middle added).
const SHORE_STEPS: Array[float] = [0.0, 0.6, 1.5, 3.0, 5.0, 8.0, 11.0, 14.0]
## Lowest ground layer of [WorldGround] the mask cuts open.
const CUT_BELOW := -0.58


## Mesh arrays of all beds of [param data] near the city; empty if there is no water there.
## [param cut]: outlines of the harbour basins, dredged with a ground of their own.
static func build(data: Dictionary, min_width: float, cut: Array[PackedVector2Array] = []) -> Array:
	var verts := PackedVector3Array()
	for r: Dictionary in data.get("rivers", []):
		var half := maxf(float(r.get("width", min_width)), min_width) * 0.5
		verts.append_array(_river(r["points"], half))
	for lake: Dictionary in data.get("lakes", []):
		verts.append_array(_lake(lake["polygon"]))
	if not cut.is_empty():
		verts = HarbourMesh.cut_triangles(verts, cut)
	if verts.is_empty():
		return []
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.generate_normals()
	return st.commit_to_arrays()


## Mask of the deep water around the city as a texture, with its box.
static func mask() -> Dictionary:
	var n := ceili(REACH * 2.0 / MASK_CELL)
	var origin := Vector2(-REACH, -REACH)
	var bytes := WaterQuery.deep_mask(origin, MASK_CELL, n, n, CUT_BELOW)
	if bytes.is_empty():
		return {}
	var per := GroundTiles.PER
	var tiles: PackedByteArray = ClassDB.class_call_static(
		WaterQuery.NATIVE, &"mask_tiles", bytes, n, n, per
	)
	for i: int in bytes.size():
		bytes[i] *= 255
	var img := Image.create_from_data(n, n, false, Image.FORMAT_L8, bytes)
	return {
		"texture": ImageTexture.create_from_image(img),
		"origin": origin,
		"size": Vector2(n, n) * MASK_CELL,
		"tiles": tiles,
		"tile": per * MASK_CELL,
		"tile_cols": ceili(float(n) / per),
	}


static func _near(p: Vector2) -> bool:
	return absf(p.x) < REACH and absf(p.y) < REACH


## Offsets across a river of half width [param half], from beyond one shore to the other.
static func _across(half: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([-(half + OUTER)])
	for e: float in SHORE_STEPS:
		if e < half:
			out.append(-half + e)
	out.append(0.0)
	for i: int in range(SHORE_STEPS.size() - 1, -1, -1):
		if SHORE_STEPS[i] < half:
			out.append(half - SHORE_STEPS[i])
	out.append(half + OUTER)
	return out


static func _river(points: Array, half: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var across := _across(half)
	var prev := PackedVector3Array()
	var n := points.size()
	for i: int in n:
		var c := Vector2(float(points[i][0]), float(points[i][1]))
		if not _near(c):
			prev.clear()
			continue
		var a: Array = points[maxi(i - 1, 0)]
		var b: Array = points[mini(i + 1, n - 1)]
		var d := Vector2(float(b[0]) - float(a[0]), float(b[1]) - float(a[1])).normalized()
		var side := Vector2(-d.y, d.x)
		var row := _row(c, side, across, half)
		if not prev.is_empty():
			_strip(out, prev, row)
		prev = row
	return out


## One cross-section: bed heights from the lookup, land height beyond the shores.
static func _row(
	c: Vector2, side: Vector2, across: PackedFloat32Array, half: float
) -> PackedVector3Array:
	var pts := PackedVector2Array()
	for o: float in across:
		pts.append(c + side * o)
	var s := WaterQuery.at_many(pts)
	var row := PackedVector3Array()
	for k: int in pts.size():
		var y := WaterQuery.CITY_EDGE - 0.01
		if absf(across[k]) < half and s.size() >= (k + 1) * WaterQuery.STRIDE:
			y = s[k * WaterQuery.STRIDE + 1]
		row.append(Vector3(pts[k].x, y, pts[k].y))
	return row


static func _strip(out: PackedVector3Array, a: PackedVector3Array, b: PackedVector3Array) -> void:
	for k: int in a.size() - 1:
		out.append_array([a[k], b[k], b[k + 1], a[k], b[k + 1], a[k + 1]])


## Lake: a strip from beyond the shore down to the floor, the floor itself below it.
static func _lake(polygon: Array) -> PackedVector3Array:
	var poly := PackedVector2Array()
	for p: Array in polygon:
		poly.append(Vector2(float(p[0]), float(p[1])))
	var out := PackedVector3Array()
	if poly.size() < 3 or not _near(poly[0]):
		return out
	var n0 := (poly[1] - poly[poly.size() - 1]).normalized().orthogonal()
	var inward := 1.0 if WaterQuery.at(poly[0] + n0 * 3.0).wet() else -1.0
	var steps := PackedFloat32Array([-OUTER])
	steps.append_array(PackedFloat32Array(SHORE_STEPS))
	var rows: Array[PackedVector3Array] = []
	for i: int in poly.size():
		var a := poly[(i + poly.size() - 1) % poly.size()]
		var b := poly[(i + 1) % poly.size()]
		var n := (b - a).normalized().orthogonal() * inward
		var row := PackedVector3Array()
		for e: float in steps:
			var q := poly[i] + n * e
			var s := WaterQuery.at(q)
			row.append(
				Vector3(q.x, s.bed if e > 0.0 and s.wet() else WaterQuery.CITY_EDGE - 0.01, q.y)
			)
		rows.append(row)
	for i: int in rows.size():
		_strip(out, rows[i], rows[(i + 1) % rows.size()])
	var floor_y := WorldGround.Y_WATER - WaterQuery.CITY_LAKE_DEPTH
	for i: int in Geometry2D.triangulate_polygon(poly):
		out.append(Vector3(poly[i].x, floor_y, poly[i].y))
	return out
