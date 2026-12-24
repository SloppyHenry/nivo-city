class_name MetroSurroundings
extends RefCounted
## What surrounds the subway of a map, as [code]MetroNative[/code] and the map check take it:
## houses and water from [MapCheckPack], streets with the heights the game gives them. Main
## thread only.

const BASIN := "becken"
## Half width of a canal bridge (m), as in the map server.
const BRIDGE_HALF := 6.0


## [param plan]: the streets of the map on [param field], as the editor keeps them; without it
## they are worked out here.
static func of(map: MapData, field: HeightField, plan: StreetPlanData = null) -> Dictionary:
	var out := MapCheckPack.pack(map, field)
	_deepen(out, field)
	var roads: Array[PackedVector3Array] = []
	var info := PackedFloat32Array()
	var streets := plan if plan != null else _plan(map, field)
	for p: StreetPlanData.Poly in streets.roads:
		var walk := _is_walk(map, p)
		roads.append(PackedVector3Array(p.points))
		info.append_array([StreetGraph.road_half(p.cls), StreetGraph.band_half(p.cls)])
		info.append_array([p.forced, 0.0 if walk else 1.0, 0.0 if walk else 1.0])
	for p: StreetPlanData.Poly in streets.bridges:
		roads.append(PackedVector3Array(p.points))
		info.append_array([BRIDGE_HALF, BRIDGE_HALF, p.forced, 1.0, 0.0])
	out["roads"] = roads
	out["road_info"] = info
	return out


static func _plan(map: MapData, field: HeightField) -> StreetPlanData:
	var ground: GroundHeight = field if field != null else GroundHeight.new()
	var out := MapPlan.to_plan(map, ground)
	if field != null:
		var follow := TerrainFollow.new()
		follow.set_field(field)
		follow.apply(out)
	return out


static func _is_walk(map: MapData, p: StreetPlanData.Poly) -> bool:
	return p.seg >= 0 and str(map.segments[p.seg]["kind"]) == "parkweg"


## The harbour basins are only outlines in the terrain: writes their floor into a copy of the
## heights and their level into the lakes.
static func _deepen(out: Dictionary, field: HeightField) -> void:
	if field == null:
		return
	var heights := field.heights.duplicate()
	var lakes: PackedFloat32Array = out["w_lakes"]
	for w: Dictionary in field.waters.works.list:
		if str(w["art"]) != BASIN:
			continue
		var level := float(w["pegel"])
		for c: int in _cells(field, w):
			heights[c] = minf(heights[c], level - float(w["tiefe"]))
			lakes.append_array([float(c), level])
	out["w_heights"] = heights
	out["w_lakes"] = lakes


## Cells of [param field] whose middle lies in the outline of basin [param w].
static func _cells(field: HeightField, w: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	var box: Rect2 = w["box"]
	var lo := field.cell_of(box.position.x, box.position.y)
	var hi := field.cell_of(box.end.x, box.end.y)
	for cy: int in range(maxi(lo.y, 0), mini(hi.y, field.rows - 1) + 1):
		for cx: int in range(maxi(lo.x, 0), mini(hi.x, field.cols - 1) + 1):
			if Geometry2D.is_point_in_polygon(field.center_of(cx, cy), w["punkte"]):
				out.append(cy * field.cols + cx)
	return out
