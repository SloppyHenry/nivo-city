class_name DistrictAmbienceMap
extends RefCounted
## Hands the map to the district ambience in Rust ([code]AmbienceNative[/code]): areas
## (districts), canal, rivers, sea and forest cells, main roads and tracks. Data only, no logic.

const NATIVE := &"AmbienceNative"
## Half widths in m of the lines that make sound: main roads and tracks.
const BUSY_HALF := 14.0
const RAIL_HALF := 10.0
## Road classes with steady traffic.
const BUSY_CLASSES: Array[int] = [
	StreetGraph.Class.MAIN, StreetGraph.Class.BOULEVARD, StreetGraph.Class.HIGHWAY
]
## Floats per river point in [member WaterSet.rivers] and the index of the width.
const RIVER_WIDTH := 2


## A ready [code]AmbienceNative[/code] for [param plan] and [param ground], or null without
## the native library. Without a plan the whole map counts as downtown.
static func build(plan: StreetPlanData, ground: GroundHeight) -> RefCounted:
	if not ClassDB.class_exists(NATIVE):
		return null
	var native := ClassDB.instantiate(NATIVE) as RefCounted
	if plan != null:
		_add_plan(native, plan)
	var field := ground as HeightField
	if field != null:
		_add_field(native, field)
	native.call(&"build")
	return native


static func _add_plan(native: RefCounted, plan: StreetPlanData) -> void:
	for area: StreetPlanData.Area in plan.areas:
		var outline := area.polygon
		if outline.size() < 3:
			outline = _rect(area.rect)
		native.call(&"add_area", area.name, outline)
	if plan.canal_rect.has_area():
		native.call(&"add_water", _rect(plan.canal_rect))
	for road: StreetPlanData.Poly in plan.roads:
		if BUSY_CLASSES.has(road.cls):
			native.call(&"add_line", "strasse", _flat(road.points), BUSY_HALF)
	for track: StreetPlanData.Poly in plan.tracks:
		native.call(&"add_line", "gleis", _flat(track.points), RAIL_HALF)


static func _add_field(native: RefCounted, f: HeightField) -> void:
	native.call(
		&"add_field",
		f.origin,
		f.cols,
		f.cell,
		f.water,
		f.heights,
		f.soil,
		HeightField.SEA_LEVEL,
		HeightField.Soil.WALD
	)
	for river: PackedFloat32Array in f.waters.rivers:
		var line := PackedVector2Array()
		var width := 0.0
		for i: int in range(0, river.size() - WaterSet.STRIDE + 1, WaterSet.STRIDE):
			line.append(Vector2(river[i], river[i + 1]))
			width = maxf(width, river[i + RIVER_WIDTH])
		native.call(&"add_line", "wasser", line, width * 0.5)
	for lake: Dictionary in f.waters.lakes:
		var cells: PackedInt32Array = lake["zellen"]
		var points := PackedVector2Array()
		for ci: int in cells:
			points.append(f.center_of(ci % f.cols, ci / f.cols))
		native.call(&"add_points", points, true)


static func _rect(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array(
		[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	)


static func _flat(points: Array[Vector3]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector3 in points:
		out.append(Vector2(p.x, p.z))
	return out
