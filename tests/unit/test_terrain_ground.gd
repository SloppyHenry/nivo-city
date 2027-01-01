extends "res://tests/test_case.gd"
## Ground patterns of the terrain ([TerrainGround]): textures, nearness map, no lines in the game.

const GAME_SHADERS: Array[String] = [
	"res://src/world/terrain/terrain.gdshader",
	"res://src/world/terrain/terrain_ghost.gdshader",
]


func _field() -> HeightField:
	return HeightField.create(Rect2(-160.0, -160.0, 320.0, 320.0))


func _road(a: Vector3, b: Vector3) -> StreetPlanData:
	var r := StreetPlanData.Poly.new()
	r.cls = 0
	r.points = [a, b]
	var plan := StreetPlanData.new()
	plan.roads = [r]
	return plan


func test_one_layer_per_kind_and_variant() -> void:
	assert_eq(TerrainGround.PATTERNS.get_layers(), 20)
	assert_eq(TerrainGround.NORMALS.get_layers(), 20)
	assert_eq(TerrainGround.MEANS.size(), TerrainGround.TINTS.size())


func test_game_terrain_has_no_lines_but_the_editor_view_keeps_them() -> void:
	for path: String in GAME_SHADERS:
		for u: Dictionary in (load(path) as Shader).get_shader_uniform_list():
			var key := str(u["name"])
			assert_false(key in ["line_color", "slope_color", "interval", "slope_interval"], key)
	var overlay := load("res://src/build/views/view_overlay.gdshader") as Shader
	assert_true(overlay.code.contains("vec4 contours("))


func test_near_image_knows_streets_and_water() -> void:
	var f := _field()
	for iz: int in f.rows:
		for ix: int in range(f.cols - 6, f.cols):
			f.water[f.idx(ix, iz)] = 1
	var plan := _road(Vector3(-100.0, 0.0, -150.0), Vector3(-100.0, 0.0, 150.0))
	var img := TerrainGround.near_image(f, plan)
	assert_eq(img.get_size(), Vector2i(20, 20))
	assert_true(img.get_pixel(3, 10).r < 0.1, "street")
	assert_almost_eq(img.get_pixel(10, 10).r, 0.5, 0.02)
	assert_true(img.get_pixel(18, 10).r > 0.9, "water")


func test_city_rivers_have_a_shore_but_no_canal() -> void:
	if not WaterQuery.available():
		return
	WaterQuery.reset()
	var f := _field()
	WaterQuery.use_field(f)
	assert_true(TerrainGround.city_water(f).is_empty(), "no city water")
	WaterQuery.use_city({"rivers": [{"points": [[-100, -400], [-100, 400]], "width": 40}]}, 10.0)
	f.waters.harbours.add(
		PackedVector2Array([Vector2(60, -90), Vector2(90, -90), Vector2(90, 90), Vector2(60, 90)]),
		3.0
	)
	f.waters.version += 1
	var wet := TerrainGround.city_water(f)
	var river := f.cell_of(-100.0, 0.0)
	var canal := f.cell_of(75.0, 0.0)
	assert_eq(wet[f.idx(river.x, river.y)], 1, "river")
	assert_eq(wet[f.idx(canal.x, canal.y)], 0, "canal with quays")
	var img := TerrainGround.near_image(f, null, wet)
	assert_true(img.get_pixel(river.x / 2, river.y / 2).r > 0.9)
	WaterQuery.reset()


func test_published_map_reaches_materials_made_before_and_after() -> void:
	var f := _field()
	var before := ShaderMaterial.new()
	before.shader = load(GAME_SHADERS[0]) as Shader
	TerrainGround.dress(before)
	TerrainGround.publish(f, TerrainGround.near_image(f, null))
	var after := ShaderMaterial.new()
	after.shader = load(GAME_SHADERS[1]) as Shader
	TerrainGround.dress(after, true)
	for mat: ShaderMaterial in [before, after]:
		assert_eq(mat.get_shader_parameter(&"ground_rect"), Vector4(-160.0, -160.0, 320.0, 320.0))
	assert_eq(after.get_shader_parameter(&"detail"), 0)


func test_asphalt_patches_leave_later_random_textures_alone() -> void:
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 7
	b.seed = 7
	RoadTextures.asphalt_texture(a)
	var mat := RoadTextures.wet_asphalt(b)
	assert_eq(a.randi(), b.randi())
	assert_eq(mat.get_shader_parameter(&"ground_patterns"), TerrainGround.PATTERNS)
