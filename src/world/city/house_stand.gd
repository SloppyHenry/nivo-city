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
	out.fill(plan, water_of(field))
	return out


## Water of [param field] as [method fill] takes it: a copy, so a worker can read it.
static func water_of(field: HeightField) -> Array:
	if field == null:
		return []
	var rivers := field.waters.rivers.duplicate()
	return [field.water.duplicate(), field.cols, field.origin, field.cell, rivers]


## Reads the streets and squares of [param plan] and the water ([method water_of]).
func fill(plan: StreetPlanData, water: Array) -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	_native = ClassDB.instantiate(NATIVE)
	for road: StreetPlanData.Poly in plan.roads:
		var line := PackedVector2Array()
		for v: Vector3 in road.points:
			line.append(Vector2(v.x, v.z))
		_native.call(&"add_street", road.cls, road.name, line)
	for pl: StreetPlanData.Plaza in plan.plazas:
		var center := Vector2(pl.center.x, pl.center.z)
		_native.call(&"add_square", center, maxf(pl.radius, maxf(pl.rx, pl.ry)))
	if not water.is_empty():
		_native.callv(&"set_water", water)


## Cells of the city ([constant CityBuildings.CELL]) in which houses may stand differently than
## with [param old].
func changed_since(old: HouseStand) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if _native == null or old._native == null:
		return out
	for c: Vector2 in _native.call(&"changed_since", old._native, CityBuildings.CELL):
		out.append(Vector2i(c))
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
