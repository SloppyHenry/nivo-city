extends SceneTree
## Load time measurement: steps of the city planning one by one (console, no image).

var _t: int = 0


func _lap(label: String) -> void:
	var now := Time.get_ticks_msec()
	print("%-28s %6d ms" % [label, now - _t])
	_t = now


func _initialize() -> void:
	_t = Time.get_ticks_msec()
	var plan_path := CityBuildings.PLAN
	var ground := GroundHeight.new()
	var plan := StreetPlanData.load_file(plan_path, ground)
	_lap("Plan laden")
	var graph := StreetGraph.build(plan)
	_lap("StreetGraph")
	BlockFinder.find(graph, plan, ground)
	_lap("BlockFinder")
	var pl := CityBuildings.plan_all(plan_path, true)
	_lap("plan_all gesamt (inkl. GLB)")
	var kit := CityBuildings.plan_kit(pl)
	_lap("plan_kit")
	kit += CityBuildings.plan_plaza_props(plan_path, pl)
	_lap("plan_plaza_props")
	kit += CityBuildings.plan_yards(pl)
	_lap("plan_yards")
	kit += CityBuildings.plan_parks(plan_path, pl)
	_lap("plan_parks")
	kit += GreeneryPlacements.placements(plan_path, pl)
	_lap("Grün Platzierungen")
	CityBuildings.plan_fences(plan_path, pl)
	_lap("plan_fences")
	print("Gebäude %d, Kit %d" % [pl.size(), kit.size()])
	quit()
