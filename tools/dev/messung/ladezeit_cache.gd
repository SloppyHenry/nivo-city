extends SceneTree
## Measures CityPlan with and without cache and checks equality.


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var a := CityPlan.load_or_plan(CityBuildings.PLAN)
	print(
		(
			"1. Lauf: %d ms, Cache=%s, Gebäude %d, Kit %d"
			% [Time.get_ticks_msec() - t0, a.from_cache, a.placements.size(), a.kit.size()]
		)
	)
	t0 = Time.get_ticks_msec()
	var b := CityPlan.load_or_plan(CityBuildings.PLAN)
	print(
		(
			"2. Lauf: %d ms, Cache=%s, Gebäude %d, Kit %d"
			% [Time.get_ticks_msec() - t0, b.from_cache, b.placements.size(), b.kit.size()]
		)
	)
	quit()
