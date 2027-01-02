class_name CityPlan
extends RefCounted
## Overall result of the city planning (buildings, parts, fences) with a disk cache
## ([PlanCache]): loaded on a hit, otherwise planned and saved.

var placements: Array[GlbPlacement] = []
var kit: Array[GlbPlacement] = []
var fences: Array[PackedVector2Array] = []
var ground := CityGround.new()
## true if the result came from the cache.
var from_cache: bool = false


## Loads or plans. [use_cache] false forces replanning (without saving); [param ready] is a
## file with a finished plan ([method load_ready]) that goes first.
static func load_or_plan(plan_path: String, use_cache: bool = true, ready: String = "") -> CityPlan:
	var given := load_ready(ready) if not ready.is_empty() else null
	return given if given != null else _cached_or_new(plan_path, use_cache)


static func _cached_or_new(plan_path: String, use_cache: bool) -> CityPlan:
	var map_name := MapSource.active_dir.get_file()
	if map_name.is_empty():
		map_name = "neontal"
	var key := PlanCache.key_for(plan_path) if use_cache else ""
	if use_cache:
		var data := PlanCache.read(map_name, key)
		var hit := _decode(data) if ModelUse.is_current(data.get("m")) else null
		if hit != null:
			return hit
	ModelUse.begin()
	var plan := plan_fresh(plan_path)
	var models := ModelUse.finish()
	if use_cache:
		var fresh := plan._encode()
		fresh["m"] = models
		if not PlanCache.write(map_name, key, fresh):
			push_warning("CityPlan: Cache nicht schreibbar")
	return plan


## Finished plan from [param file] (JSON with "plan"); null if it is missing or outdated.
## Models that no longer exist are left out.
static func load_ready(file: String) -> CityPlan:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not raw is Dictionary:
		return null
	var data: Variant = Marshalls.base64_to_variant(str((raw as Dictionary).get("plan", "")))
	var out := _decode(data as Dictionary) if data is Dictionary else null
	if out == null:
		push_error("CityPlan: %s is outdated, make it anew (menu_plan.gd)" % file)
	else:
		var there := func(p: GlbPlacement) -> bool: return ResourceLoader.exists(p.path())
		out.placements.assign(out.placements.filter(there))
		out.kit.assign(out.kit.filter(there))
	return out


## Plans without the cache.
static func plan_fresh(plan_path: String) -> CityPlan:
	var out := CityPlan.new()
	PlanBasis.begin()
	var basis := PlanBasis.of(plan_path)
	out.placements = CityBuildings.plan_all(plan_path, CityBuildings.GAME_USES_EDITOR_DATA)
	var b := out.placements
	out.kit = CityBuildings.plan_kit(b)
	var green := basis.cover().keep_off(
		(
			CityBuildings.plan_plaza_props(plan_path, b)
			+ CityBuildings.plan_yards(b)
			+ CityBuildings.plan_parks(plan_path, b)
		)
	)
	green += StreetTreePlanner.plan(
		basis.graph, DoorClearance.build(b), basis.cover(), StoredHeights.of(basis.plan)
	)
	out.kit += MapPlaces.keep_off(green, plan_path)
	if CityBuildings.GAME_USES_EDITOR_DATA:
		out.kit += GreeneryPlacements.placements(plan_path, b)
	out.kit = WaterDry.drop_wet(out.kit, WaterDry.field_of(plan_path))  # plants, furniture
	out.kit = Forecourts.keep_off(out.kit, b)
	out.fences = CityBuildings.plan_fences(plan_path, b)
	var painted := MapSource.districts(plan_path)
	out.ground = CityGround.plan(basis.graph, basis.plan, basis.blocks(), b, painted)
	# last: both versions have the same outline
	HouseStand.of(basis.plan, HouseStand.field_of(plan_path)).settle_all(b)
	PlanBasis.finish()
	return out


func _encode() -> Dictionary:
	return {"p": _pack(placements), "k": _pack(kit), "f": fences, "g": ground.encode()}


static func _pack(list: Array[GlbPlacement]) -> Array:
	var out: Array = []
	for p: GlbPlacement in list:
		out.append(
			[
				p.group,
				p.model,
				p.transform,
				p.footprint,
				p.area_name,
				p.addon,
				p.addon_offset,
				p.setback,
				p.pave,
				p.on_profile,
				p.shop
			]
		)
	return out


## null for empty or invalid [data].
static func _decode(data: Dictionary) -> CityPlan:
	if not (data.get("p") is Array and data.get("k") is Array and data.get("f") is Array):
		return null
	var out := CityPlan.new()
	if not (_unpack(data["p"], out.placements) and _unpack(data["k"], out.kit)):
		return null
	for poly: Variant in data["f"]:
		if not poly is PackedVector2Array:
			return null
		out.fences.append(poly)
	out.ground = CityGround.decode(data.get("g"))
	if out.ground == null:
		return null
	out.from_cache = true
	return out


static func _unpack(rows: Array, into: Array[GlbPlacement]) -> bool:
	for r: Variant in rows:
		if not (r is Array and r.size() == 11):
			return false
		var ok: bool = (
			r[0] is String
			and r[1] is String
			and r[2] is Transform3D
			and r[3] is PackedVector2Array
			and r[4] is String
			and r[5] is String
			and r[6] is Vector3
			and (r[7] is float)
			and r[8] is PackedVector2Array
			and r[9] is bool
			and r[10] is Dictionary
		)
		if not ok:
			return false
		var p := GlbPlacement.new()
		p.group = r[0]
		p.model = r[1]
		p.transform = r[2]
		p.footprint = r[3]
		p.area_name = r[4]
		p.addon = r[5]
		p.addon_offset = r[6]
		p.setback = r[7]
		p.pave = r[8]
		p.on_profile = r[9]
		p.shop = r[10]
		into.append(p)
	return true
