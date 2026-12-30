class_name HouseStand
extends RefCounted
## Shop or home by place: along the larger streets, at corners, around squares and in the first
## row at a river a house with a shop stands as one, in quiet side streets in its home version
## (`<model>_wohnen`). The rule is in Rust (`native/rust/src/hausart/standort.rs`); this feeds it
## with the streets, squares and water of the map. The map
## always names the shop ([method HouseKind.stem]) and may fix the kind of a house by hand.

const NATIVE := &"HousePlaceNative"

var _native: RefCounted


## The rule for the streets of [param plan] and the water of [param field] (null = flat map);
## without the native library houses stay as they are.
static func of(plan: StreetPlanData, field: HeightField = null) -> HouseStand:
	var out := HouseStand.new()
	if not ClassDB.class_exists(NATIVE):
		return out
	out._native = ClassDB.instantiate(NATIVE)
	for road: StreetPlanData.Poly in plan.roads:
		var line := PackedVector2Array()
		for v: Vector3 in road.points:
			line.append(Vector2(v.x, v.z))
		out._native.call(&"add_street", road.cls, road.name, line)
	for pl: StreetPlanData.Plaza in plan.plazas:
		var center := Vector2(pl.center.x, pl.center.z)
		out._native.call(&"add_square", center, maxf(pl.radius, maxf(pl.rx, pl.ry)))
	if field != null:
		var rivers := field.waters.rivers
		out._native.call(&"set_water", field.water, field.cols, field.origin, field.cell, rivers)
	return out


## Terrain of the map behind [param plan_path], for its water; null for a flat map.
static func field_of(plan_path: String) -> HeightField:
	var field := WaterDry.field_of(plan_path)
	var map := MapSource.map_for(plan_path) if field == null else null
	if map == null or map.terrain.is_empty():
		return field
	return TerrainCodec.decode(map.terrain)


## Gives [param p] the model that belongs where it stands; true if that changed it.
func settle(p: GlbPlacement) -> bool:
	var before := p.model
	p.model = model_for(p)
	ModelUse.note(p.group + "/" + p.model)  # the cache of the plan checks this model too
	return p.model != before


## Name of the model that belongs where [param p] stands.
func model_for(p: GlbPlacement) -> String:
	var key := p.group + "/" + p.model
	var stem := HouseKind.stem(key)
	if _native == null or not HouseKind.has_home(stem):
		return p.model
	var changes := "" if p.shop.is_empty() else JSON.stringify(p.shop)
	var rect := BuildingAssets.rect(stem)
	var now := str(_native.call(&"model_at", key, p.transform, rect, changes))
	return now.get_slice("/", 1)


func settle_all(list: Array[GlbPlacement]) -> void:
	for p: GlbPlacement in list:
		settle(p)
