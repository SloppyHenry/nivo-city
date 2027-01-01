extends "res://tests/test_case.gd"
## Under water: fixed spread of the ground's things, the water line and the sound state.


func test_spread_is_fixed_by_position() -> void:
	for x: int in range(-20, 20, 3):
		var c := Vector2i(x, x * 7 - 11)
		assert_eq(UnderwaterScatter.kind_of(c, true), UnderwaterScatter.kind_of(c, true))
		assert_eq(UnderwaterScatter.spot(c), UnderwaterScatter.spot(c))


func test_spread_shares_and_simple_stage() -> void:
	var counts := {}
	var plants_simple := 0
	for z: int in 60:
		for x: int in 60:
			var c := Vector2i(x - 30, z - 30)
			var k := UnderwaterScatter.kind_of(c, true)
			counts[k] = int(counts.get(k, 0)) + 1
			var simple := UnderwaterScatter.kind_of(c, false)
			if simple in [UnderwaterScatter.Kind.PLANT, UnderwaterScatter.Kind.LOW_PLANT]:
				plants_simple += 1
	var plants := (
		int(counts.get(UnderwaterScatter.Kind.PLANT, 0))
		+ int(counts.get(UnderwaterScatter.Kind.LOW_PLANT, 0))
	)
	assert_true(plants > 600 and plants < 1000, "plants %d" % plants)
	assert_true(plants_simple < plants, "simple stage has fewer plants")
	assert_true(int(counts.get(UnderwaterScatter.Kind.FIND, 0)) < 120, "finds are rare")


func test_spot_stays_inside_its_cell() -> void:
	var c := Vector2i(5, -3)
	var s := UnderwaterScatter.spot(c)
	var cell := UnderwaterScatter.CELL
	assert_true(s.x > c.x * cell and s.x < (c.x + 1) * cell)
	assert_true(s.y > c.y * cell and s.y < (c.y + 1) * cell)


func test_cells_near_only_in_radius() -> void:
	var cells := UnderwaterScatter.cells_near(Vector2(10, 10), 24.0)
	for c: Vector2i in cells:
		var mid := (Vector2(c) + Vector2(0.5, 0.5)) * UnderwaterScatter.CELL
		assert_true(mid.distance_to(Vector2(10, 10)) <= 24.0)
	assert_true(cells.size() > 250)


func test_water_line_straight_at_surface_and_soft() -> void:
	var mid := UnderwaterLine.height(2.0, 0.0, 0.03)
	var edge := UnderwaterLine.height(2.0, 0.5, 0.03)
	assert_almost_eq(edge, 2.0, 0.0001)
	assert_almost_eq(mid, 2.0, 0.0001, "one straight line, meets the drawn surface")
	assert_eq(UnderwaterLine.cover(mid - 0.1, 2.0, 0.0, 0.03), 1.0)
	assert_eq(UnderwaterLine.cover(mid + 0.1, 2.0, 0.0, 0.03), 0.0)
	assert_almost_eq(UnderwaterLine.cover(mid, 2.0, 0.0, 0.03), 0.5, 0.001)


func test_look_needed_only_near_or_below_surface() -> void:
	assert_false(UnderwaterLine.needed(5.0, 4.9, NAN), "dry land")
	assert_false(UnderwaterLine.needed(3.0, 2.9, 2.0), "well above")
	assert_true(UnderwaterLine.needed(2.1, 2.05, 2.0), "on the line")
	assert_true(UnderwaterLine.needed(1.0, 0.9, 2.0), "below")


func test_ease_in_and_out_without_jump() -> void:
	var u := 0.0
	u = UnderwaterLine.ease(u, 1.0, 0.05)
	assert_true(u > 0.0 and u < 1.0, "eases in")
	for i: int in 10:
		u = UnderwaterLine.ease(u, 1.0, 0.05)
	assert_eq(u, 1.0)
	u = UnderwaterLine.ease(u, 0.0, 0.05)
	assert_true(u > 0.0 and u < 1.0, "eases out")


func test_sound_muffled_only_under_water_and_not_in_pause() -> void:
	assert_true(UnderwaterSound.should_muffle(true, false))
	assert_false(UnderwaterSound.should_muffle(true, true), "pause menu sounds clear")
	assert_false(UnderwaterSound.should_muffle(false, false))


func test_sound_back_when_node_leaves() -> void:
	var s := UnderwaterSound.new()
	var sfx := AudioServer.get_bus_index(&"SFX")
	if sfx < 0:
		AudioServer.add_bus()
		sfx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(sfx, &"SFX")
	s._apply(true)
	var at := UnderwaterSound._effect_index(sfx)
	assert_true(
		at >= 0 and AudioServer.is_bus_effect_enabled(sfx, at),
		"muffled bus=%d at=%d n=%d" % [sfx, at, AudioServer.get_bus_effect_count(sfx)]
	)
	s._exit_tree()
	assert_false(s.muffled)
	s.free()
	assert_false(AudioServer.is_bus_effect_enabled(sfx, at), "clear again after leaving")


func test_drawn_height_per_water() -> void:
	# A map with city water and its own river: each water decides on its own.
	assert_almost_eq(WaterQuery.drawn_at(WorldGround.Y_WATER), WorldGround.Y_WATER, 0.0001, "city")
	assert_almost_eq(WaterQuery.drawn_at(0.5), 0.25, 0.0001, "map river 0.25 m lower")
	assert_almost_eq(WaterQuery.drawn_at(-1.0), -1.25, 0.0001, "map water below the city level")


func test_line_on_horizon_close_to_surface() -> void:
	assert_eq(UnderwaterLine.snap(1.0, 1.01), 1.01, "+1 cm: on the eye")
	assert_eq(UnderwaterLine.snap(1.0, 0.99), 0.99, "-1 cm: on the eye")
	assert_eq(UnderwaterLine.snap(1.0, 1.05), 1.0, "+5 cm: at the surface")


func _city_tile(with_city: bool) -> Array:
	WaterQuery.reset()
	if with_city:
		var lake := [[-30, -30], [30, -30], [30, 30], [-30, 30]]
		WaterQuery.use_city({"lakes": [{"polygon": lake}]}, 4.0)
	var f := HeightField.create(Rect2(-64, -64, 256, 256))
	f.heights[0] = 0.5  # painted somewhere: the tile is drawn
	var t := f.cell_of(0, 0) / HeightField.TILE
	var raw := TerrainTileMesher.build(f, t, 1, f)
	return [raw, TerrainCityWater.apply(f, raw)]


func test_terrain_below_city_water_lies_under_the_bed() -> void:
	var pair := _city_tile(true)
	var before: PackedVector3Array = pair[0][0]
	var after: PackedVector3Array = pair[1][0]
	var mid := -1
	var shore := -1
	for i: int in before.size():
		var p := Vector2(before[i].x, before[i].z)
		if mid < 0 and p.length() < 6.0:
			mid = i
		if shore < 0 and absf(p.x) < 6.0 and p.y > 34.0 and p.y < 50.0:
			shore = i
	assert_true(mid >= 0 and shore >= 0, "points found")
	var bed := WaterQuery.at(Vector2(after[mid].x, after[mid].z)).bed
	assert_true(after[mid].y <= bed - 0.1, "middle of the lake under the bed y=%.2f" % after[mid].y)
	var moved := Vector3(before[shore].x, before[shore].y, 30.0)
	assert_true(after[shore].distance_to(moved) < 0.1, "last dry point stands on the shore")
	WaterQuery.reset()


func test_terrain_without_city_water_unchanged() -> void:
	var pair := _city_tile(false)
	assert_eq(pair[1], pair[0], "same arrays without city water")
	WaterQuery.reset()


func test_terrain_tiles_keep_equal_edges_under_city_water() -> void:
	WaterQuery.reset()
	var f := HeightField.create(Rect2(-512, -512, 1024, 1024))
	f.heights[0] = 0.5
	var t := f.cell_of(0, 0) / HeightField.TILE
	var edge_x := f.tile_rect(t).end.x
	# Lake across the shared edge, its shore line running along the tiles.
	var lake := [[edge_x - 40, -30], [edge_x + 40, -30], [edge_x + 40, 30], [edge_x - 40, 34]]
	WaterQuery.use_city({"lakes": [{"polygon": lake}]}, 4.0)
	var a: PackedVector3Array = TerrainCityWater.apply(f, TerrainTileMesher.build(f, t, 1, f))[0]
	var b: PackedVector3Array = (
		TerrainCityWater.apply(f, TerrainTileMesher.build(f, t + Vector2i(1, 0), 1, f))[0]
	)
	var side := roundi(sqrt(float(a.size())))
	var lowered := 0
	for k: int in side:
		var pa := a[k * side + side - 1]
		var pb := b[k * side]
		if absf(pa.x - pb.x) < 0.01 and absf(pa.z - pb.z) < 0.01:
			assert_almost_eq(pa.y, pb.y, 0.0001, "same edge height at z=%.1f" % pa.z)
			lowered += 1 if pa.y < -1.0 else 0
	assert_true(lowered > 0, "the edge crosses the lake")
	WaterQuery.reset()


func test_map_with_city_and_own_water_draws_both_right() -> void:
	WaterQuery.reset()
	var f := HeightField.create(Rect2(-64, -64, 256, 256))
	var c := f.cell_of(100, 100)
	for dz: int in range(-3, 4):
		for dx: int in range(-3, 4):
			f.water[f.idx(c.x + dx, c.y + dz)] = 1  # painted sea of the map
			f.heights[f.idx(c.x + dx, c.y + dz)] = -3.0
	WaterQuery.use_field(f)
	WaterQuery.use_city({"lakes": [{"polygon": [[-20, -20], [20, -20], [20, 20], [-20, 20]]}]}, 4.0)
	var city := WaterQuery.at(Vector2(0, 0))
	var own := WaterQuery.at(Vector2(100, 100))
	assert_true(city.wet() and own.wet(), "both wet city=%s own=%s" % [city.wet(), own.wet()])
	assert_almost_eq(WaterQuery.drawn_at(city.level), WorldGround.Y_WATER, 0.0001, "city")
	assert_almost_eq(
		WaterQuery.drawn_at(own.level),
		TerrainTileMesher.WATER_LEVEL - TerrainMesh.SINK,
		0.0001,
		"own sea where the tile draws it"
	)
	WaterQuery.reset()


func test_terrain_under_slanted_shore_has_no_plate_in_the_water() -> void:
	# A shore at 45° to the grid: no point of the terrain stays in the water above the bed.
	WaterQuery.reset()
	var lake := [[0, -40], [40, 0], [0, 40], [-40, 0]]
	WaterQuery.use_city({"lakes": [{"polygon": lake}]}, 4.0)
	var f := HeightField.create(Rect2(-64, -64, 256, 256))
	f.heights[0] = 0.5
	var t := f.cell_of(0, 0) / HeightField.TILE
	var after: PackedVector3Array = (
		TerrainCityWater.apply(f, TerrainTileMesher.build(f, t, 1, f))[0]
	)
	var wet := 0
	for v: Vector3 in after:
		var s := WaterQuery.at(Vector2(v.x, v.z))
		if s.wet() and absf(s.level - WorldGround.Y_WATER) < 0.001:
			wet += 1
			assert_true(v.y <= s.bed - 0.1, "under the bed at (%.0f, %.0f)" % [v.x, v.z])
	assert_true(wet > 10, "points in the lake: %d" % wet)
	WaterQuery.reset()


func test_terrain_under_a_hill_over_city_water_stays() -> void:
	# The city lake runs on below a hill of the map: land there, so no gorge; open shore goes down.
	WaterQuery.reset()
	var lake := [[-30, -30], [30, -30], [30, 30], [-30, 30]]
	WaterQuery.use_city({"lakes": [{"polygon": lake}]}, 4.0)
	var f := HeightField.create(Rect2(-64, -64, 256, 256))
	var x0 := f.cell_of(0, 0).x
	for i: int in f.heights.size():
		f.heights[i] = 6.0 if i % f.cols > x0 else 0.0
	WaterQuery.use_field(f)
	var t := f.cell_of(0, 0) / HeightField.TILE
	var raw := TerrainTileMesher.build(f, t, 1, f)
	var after: PackedVector3Array = TerrainCityWater.apply(f, raw)[0]
	var before: PackedVector3Array = raw[0]
	var open := 0
	for i: int in before.size():
		var p := Vector2(before[i].x, before[i].z)
		if p.x > 8.0 and p.x < 26.0 and absf(p.y) < 26.0:
			assert_eq(after[i], before[i], "under the hill unchanged at (%.0f, %.0f)" % [p.x, p.y])
		elif p.x < -8.0 and p.x > -26.0 and absf(p.y) < 26.0:
			open += 1
			assert_true(after[i].y < before[i].y, "open shore lowered at (%.0f, %.0f)" % [p.x, p.y])
	assert_true(open > 4, "open points: %d" % open)
	WaterQuery.reset()


func test_glowing_groups_fixed_and_from_the_palette() -> void:
	var groups := 0
	var simple := 0
	var colors := {}
	for z: int in range(-15, 15):
		for x: int in range(-15, 15):
			var c := Vector2i(x, z)
			var list := UnderwaterReef.clumps(c, true)
			assert_eq(list, UnderwaterReef.clumps(c, true), "same for every player")
			simple += 0 if UnderwaterReef.clumps(c, false).is_empty() else 1
			if list.is_empty():
				continue
			groups += 1
			assert_true(list.size() >= 3 and list.size() <= 5, "clumps %d" % list.size())
			for i: int in list.size():
				var glow := UnderwaterReef.glow_of(c, i)
				assert_true(glow in NeonPalette.NEON_COLORS, "neon colour")
				colors[glow] = true
	assert_true(groups > 300 and groups < 460, "groups %d of 900" % groups)
	assert_true(simple < groups, "simple stage has fewer groups")
	assert_eq(colors.size(), 3, "cyan, magenta and violet")


func test_light_patches_fit_the_look() -> void:
	var look := load("res://src/world/terrain/water/underwater_look.gdshader") as Shader
	assert_true(look.code.contains("MAX_POOLS = %d;" % UnderwaterReef.MAX_POOLS), "array length")
	WaterQuery.reset()
	var lake := [[-60, -60], [60, -60], [60, 60], [-60, 60]]
	WaterQuery.use_city({"lakes": [{"polygon": lake}]}, 4.0)
	var reef := UnderwaterReef.new()
	reef.setup(BoxMesh.new(), BoxMesh.new(), UnderwaterBed.SWAY)
	reef.rebuild(Vector2.ZERO, UnderwaterBed.RADIUS, true)
	assert_true(reef.pool_count > 3, "patches %d" % reef.pool_count)
	assert_eq(reef.pools.size(), UnderwaterReef.MAX_POOLS)
	assert_eq(reef.pool_colors.size(), UnderwaterReef.MAX_POOLS)
	reef.free()
	WaterQuery.reset()


func test_few_fish_glow() -> void:
	var fish := UnderwaterLife._fish_material()
	assert_eq(fish.get_shader_parameter(&"glow"), NeonPalette.NEON_CYAN, "fish stripe")
	assert_true(float(fish.get_shader_parameter(&"glow_share")) <= 0.2, "few fish glow")
