extends SceneTree
## Second step of the city behind the main menu, after `menu_map.py`: takes the houses, plants
## and furniture that stand in its rectangle on the map of Nivo and writes them as a finished
## plan ([method CityPlan.load_ready]), so that the menu plans nothing.
## Call (headless): godot --path . --script tools/dev/start.gd -- res://tools/dev/karten/menu_plan.gd


func _initialize() -> void:
	MapSource.active_dir = MenuCity.CITY
	MapSource.reset()
	var box := MapSource.map_for(CityBuildings.PLAN).bounds
	MapSource.active_dir = ""
	MapSource.reset()
	var whole := CityPlan.plan_fresh(CityBuildings.PLAN)
	var out := CityPlan.new()
	for p: GlbPlacement in whole.placements:
		if box.has_point(_at(p)):
			out.placements.append(p)
	for p: GlbPlacement in whole.kit:
		if box.has_point(_at(p)):
			out.kit.append(p)
	for line: PackedVector2Array in whole.fences:
		if box.has_point(line[0]) and box.has_point(line[line.size() - 1]):
			out.fences.append(line)
	MapSource.active_dir = MenuCity.CITY
	MapSource.reset()
	var basis := PlanBasis.of(CityBuildings.PLAN)
	out.ground = CityGround.plan(basis.graph, basis.plan, basis.blocks(), out.placements)
	var f := FileAccess.open(MenuCity.PLAN, FileAccess.WRITE)
	f.store_line(JSON.stringify({"plan": Marshalls.variant_to_base64(out._encode())}))
	f.close()
	print("%d houses, %d small things" % [out.placements.size(), out.kit.size()])
	quit()


static func _at(p: GlbPlacement) -> Vector2:
	return Vector2(p.transform.origin.x, p.transform.origin.z)
