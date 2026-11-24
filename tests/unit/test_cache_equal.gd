extends "res://tests/test_case.gd"
## Stadt mit Cache == Stadt ohne Cache (Neontal). Liegt ein Cache vom letzten
## Lauf vor, stammt er evtl. aus älterem Code: weicht er ab, wurde vergessen,
## [constant PlanCache.CACHE_VERSION] zu erhöhen. Langsam (Neuplanung ~45 s).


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
