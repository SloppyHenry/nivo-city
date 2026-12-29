class_name HouseStand
extends RefCounted
## Shop or home by place: along the larger streets and at corners a house with a shop stands as
## one, in quiet side streets in its home version (`<model>_wohnen`). The rule is in Rust
## (`native/rust/src/hausart/standort.rs`); this feeds it with the streets of the map. The map
## always names the shop ([method HouseKind.stem]) and may fix the kind of a house by hand.

const NATIVE := &"HousePlaceNative"

var _native: RefCounted


## The rule for the streets of [param plan]; without the native library houses stay as they are.
static func of(plan: StreetPlanData) -> HouseStand:
	var out := HouseStand.new()
	if not ClassDB.class_exists(NATIVE):
		return out
	out._native = ClassDB.instantiate(NATIVE)
	for road: StreetPlanData.Poly in plan.roads:
		var line := PackedVector2Array()
		for v: Vector3 in road.points:
			line.append(Vector2(v.x, v.z))
		out._native.call(&"add_street", road.cls, line)
	return out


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
