extends "res://tests/test_case.gd"
## The pubs, bars and clubs in the default city: they stand free, sell drinks, and people
## get to them on foot.

static var _placed: Array[GlbPlacement] = []


static func _houses() -> Array[GlbPlacement]:
	if _placed.is_empty():
		_placed = CityBuildings.plan_all(MapSource.LEGACY_PLAN)
	return _placed


static func _key(p: GlbPlacement) -> String:
	return p.group + "/" + p.model


func test_every_model_stands_in_the_city() -> void:
	var seen := {}
	for p: GlbPlacement in _houses():
		seen[_key(p)] = true
	for key: String in NightlifeModels.all():
		assert_true(seen.has(key), key)


func test_nothing_stands_on_a_house_or_its_terrace() -> void:
	for mine: GlbPlacement in _houses():
		if mine.group != NightlifeModels.GROUP:
			continue
		var lot := _world(mine, NightlifeModels.lot(_key(mine)).grow(-0.2))
		for other: GlbPlacement in _houses():
			if other == mine or other.transform.origin.distance_to(mine.transform.origin) > 60.0:
				continue
			var hit := Geometry2D.intersect_polygons(
				lot, _world(other, BuildingAssets.rect(_key(other)))
			)
			assert_true(hit.is_empty(), "%s on %s" % [_key(other), _key(mine)])


func test_no_wall_stands_right_in_front_of_a_door() -> void:
	for mine: GlbPlacement in _houses():
		if mine.group != NightlifeModels.GROUP:
			continue
		var door: Dictionary = ShopMap.entrance(mine)
		var at := Vector2(door["pos"].x, door["pos"].z)
		for other: GlbPlacement in _houses():
			if other == mine or other.transform.origin.distance_to(mine.transform.origin) > 60.0:
				continue
			var walls := _world(other, BuildingAssets.rect(_key(other)))
			for k: int in range(1, 7):
				var p: Vector2 = at + door["dir"] * float(k)
				var there := Geometry2D.is_point_in_polygon(p, walls)
				assert_false(there, "%s %d m before %s" % [_key(other), k, _key(mine)])


func test_every_house_has_a_counter() -> void:
	var map := ShopMap.of(_houses())
	var served := {}
	for site: Dictionary in map.sites:
		if str(site["art"]) in ["bar", "club"]:
			var house: GlbPlacement = _houses()[int(site["gebaeude"])]
			served[_key(house)] = true
			var at := Vector3(float(site["x"]), 0.0, float(site["z"]))
			assert_true(at.distance_to(house.transform.origin) < 20.0, _key(house))
	# Ordinary houses may have a bar as their business, too.
	for key: String in NightlifeModels.all():
		assert_true(served.has(key), key)


func test_footpath_leads_to_the_beach_bar() -> void:
	var basis := PlanBasis.of(MapSource.LEGACY_PLAN)
	var layout := GraphTrafficLayout.build(basis.graph, basis.plan)
	var walks := GraphSidewalks.build(basis.graph, layout)
	var before := walks.graph.nodes.size()
	FootpathWalks.join(walks, basis.plan.roads)
	var g := walks.graph
	assert_true(g.nodes.size() > before + 5, "path nodes")
	var bar := Vector2(-150.0, -477.0)
	var start := g.nearest_node(bar)
	assert_true(g.nodes[start].distance_to(bar) < 8.0, "path passes the bar: %s" % g.nodes[start])
	var open: Array[int] = [start]
	var seen := {start: true}
	while not open.is_empty() and seen.size() < 200:
		for n: int in g.neighbors[open.pop_back()]:
			if not seen.has(n):
				seen[n] = true
				open.append(n)
	assert_true(seen.size() >= 200, "joined to the sidewalks: %d" % seen.size())


static func _world(p: GlbPlacement, r: Rect2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var at := r.position + r.size * c
		var w: Vector3 = p.transform * Vector3(at.x, 0.0, at.y)
		out.append(Vector2(w.x, w.z))
	return out
