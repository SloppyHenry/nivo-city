class_name WaterDry
extends RefCounted
## Dry land for the city ([code]WaterNative[/code], Rust): houses, plants and furniture planned
## for a map stay out of its rivers, lakes, harbour basins and dam lakes, and players spawn on
## a street at ground level (no tunnel, no bridge, no water). Maps without water of their own
## (`gelaende.gewaesser`, `gelaende.wasserbau`, `gelaende.hafenbecken`) stay untouched.

## Room between a footprint and the water edge in m.
const MARGIN := 1.0
## Half size of the probe square for things without a footprint (trees, benches) in m.
const POINT_HALF := 0.75
## Made for the edge of the water: these stay where the map puts them.
const AT_EDGE: PackedStringArray = [
	"fahrgeschaefte/mondrad_uferplatz",
	"props/kanalgelaender",
	"props/kanalgelaender_neon",
	"props/kanalgelaender_pfosten",
	"props/kanalgelaender_pfosten_neon",
]

## Switches the filter off (before/after comparisons in tests and tools).
static var off := false
static var _map_id: int = 0
static var _field: HeightField = null


## Terrain of the map behind [param plan_path] if it has rivers or lakes; otherwise null.
static func field_of(plan_path: String) -> HeightField:
	var map := MapSource.map_for(plan_path)
	if off or map == null or not _has_water(map):
		return null
	if map.get_instance_id() != _map_id:
		_map_id = map.get_instance_id()
		_field = TerrainCodec.decode(map.terrain)
	return _field


## [param list] without the placements that reach into water of [param f];
## [param list] itself when [param f] is null (nothing changes).
static func drop_wet(list: Array[GlbPlacement], f: HeightField) -> Array[GlbPlacement]:
	if f == null or list.is_empty() or not ClassDB.class_exists(&"WaterNative"):
		return list
	var shapes: Array[PackedVector2Array] = []
	for p: GlbPlacement in list:
		shapes.append(p.footprint if p.footprint.size() >= 3 else _square(p.transform.origin))
	var wet: PackedByteArray = ClassDB.class_call_static(
		&"WaterNative",
		&"wet_shapes",
		f.waters.rivers,
		lake_cells(f),
		Vector2i(f.cols, f.rows),
		f.origin,
		f.cell,
		shapes,
		MARGIN
	)
	var basins := _basins(f)
	var out: Array[GlbPlacement] = []
	for i: int in list.size():
		var stays := AT_EDGE.has(list[i].group + "/" + list[i].model)
		if stays or (wet[i] == 0 and not _in_basin(shapes[i], basins)):
			out.append(list[i])
	return out


## Nearest point to [param start] on a street of [param map] where a player may appear:
## {pos: Vector2, dir: Vector2}; empty without one (or without the Rust extension).
static func spawn(map: MapData, start: Vector2) -> Dictionary:
	if not ClassDB.class_exists(&"WaterNative"):
		return {}
	var f := TerrainCodec.decode(map.terrain) if not map.terrain.is_empty() else null
	var heights := f.heights if f != null else PackedFloat32Array()
	var size := Vector2i(f.cols, f.rows) if f != null else Vector2i.ZERO
	var res: PackedFloat32Array = ClassDB.class_call_static(
		&"WaterNative",
		&"spawn_point",
		heights,
		size,
		f.origin if f != null else Vector2.ZERO,
		f.cell if f != null else HeightField.CELL,
		f.water if f != null else PackedByteArray(),
		f.waters.rivers if f != null else ([] as Array[PackedFloat32Array]),
		lake_cells(f),
		street_lines(map),
		start
	)
	if res.size() < 4:
		return {}
	return {"pos": Vector2(res[0], res[1]), "dir": Vector2(res[2], res[3])}


## Lines of all streets (kind `strasse`) with their stored height (profile), NAN = on the
## ground. Streets built as tunnel or bridge are left out.
static func street_lines(map: MapData) -> Array[PackedVector3Array]:
	var idx := MapGeometry.node_index(map)
	var out: Array[PackedVector3Array] = []
	for seg: Dictionary in map.segments:
		if str(seg.get("kind", "")) != "strasse" or seg.has(StreetKind.KEY):
			continue
		var line := MapGeometry.polyline(seg, idx)
		if line.size() < 2:
			continue
		var prof: Variant = seg.get("profil", [])
		var pts := PackedVector3Array()
		if SegmentProfile.valid(prof, SegmentProfile.length(line)):
			for p: Vector3 in SegmentProfile.apply(line, prof as Array):
				pts.append(p)
		else:
			for p: Vector2 in line:
				pts.append(Vector3(p.x, NAN, p.y))
		out.append(pts)
	return out


## All lake cells of [param f], dam lakes too (cell index row * cols + column); empty for null.
static func lake_cells(f: HeightField) -> PackedInt32Array:
	var out := PackedInt32Array()
	if f != null:
		for l: Dictionary in f.waters.lakes + f.waters.works.list:
			out.append_array(l.get("zellen", PackedInt32Array()) as PackedInt32Array)
	return out


static func _has_water(map: MapData) -> bool:
	var w: Variant = map.terrain.get("gewaesser")
	if map.terrain.has(HarbourBasins.KEY):
		return true
	return map.terrain.has("wasserbau") or (w is Array and not (w as Array).is_empty())


## Outlines of the harbour basins of [param f] (built ones and those in the city water),
## [constant MARGIN] wider.
static func _basins(f: HeightField) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for w: Dictionary in f.waters.works.list:
		if str(w["art"]) == "becken":
			out.append_array(Geometry2D.offset_polygon(w["punkte"], MARGIN))
	for outline: PackedVector2Array in f.waters.harbours.outlines():
		out.append_array(Geometry2D.offset_polygon(outline, MARGIN))
	return out


static func _in_basin(shape: PackedVector2Array, basins: Array[PackedVector2Array]) -> bool:
	for b: PackedVector2Array in basins:
		if not Geometry2D.intersect_polygons(shape, b).is_empty():
			return true
	return false


static func _square(at: Vector3) -> PackedVector2Array:
	var h := POINT_HALF
	return PackedVector2Array(
		[
			Vector2(at.x - h, at.z - h),
			Vector2(at.x + h, at.z - h),
			Vector2(at.x + h, at.z + h),
			Vector2(at.x - h, at.z + h)
		]
	)
