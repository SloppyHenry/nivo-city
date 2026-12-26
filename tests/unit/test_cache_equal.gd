extends "res://tests/test_case.gd"
## City with cache == city without cache (Neontal). If a cache from the last
## run exists, it may come from older code: if it differs, someone forgot to bump
## [constant PlanCache.CACHE_VERSION]. Slow (replanning ~45 s).


func test_streets_cache_equals_fresh() -> void:
	var sb := StreetBuilder.new()
	sb.build()
	var cached := StreetMeshCache.load_or_build(sb.plan, StreetBuilder.PLAN, sb.ground)
	var fresh := StreetMeshCache.build_fresh(sb.plan, sb.ground)
	sb.free()
	assert_true(
		(
			var_to_bytes(StreetMeshCache._encode(cached))
			== var_to_bytes(StreetMeshCache._encode(fresh))
		),
		"Straßen-Cache weicht ab: PlanCache.CACHE_VERSION erhöhen"
	)


func test_city_cache_equals_fresh() -> void:
	var cached := CityPlan.load_or_plan(CityBuildings.PLAN)
	var fresh := CityPlan.plan_fresh(CityBuildings.PLAN)
	assert_true(
		var_to_bytes(cached._encode()) == var_to_bytes(fresh._encode()),
		"Stadt-Cache weicht ab: PlanCache.CACHE_VERSION erhöhen"
	)


## Every model the plan contains is among those the cache checks ([ModelUse]).
func test_city_cache_checks_every_model() -> void:
	var plan := CityPlan.load_or_plan(CityBuildings.PLAN)
	var key := PlanCache.key_for(CityBuildings.PLAN)
	var used: Dictionary = PlanCache.read(PlanCache.active_map(), key).get("m", {})
	assert_true(ModelUse.is_current(used))
	for p: GlbPlacement in plan.placements:
		var model := p.group + "/" + p.model
		assert_true(p.group.is_empty() or used.has(model), "nicht geprüft: " + model)
