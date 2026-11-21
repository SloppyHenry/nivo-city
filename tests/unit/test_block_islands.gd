extends "res://tests/test_case.gd"
## Times-Square-Inseln (E3 S2.7): Erkennung am Broadway, Modell nach Fläche.

const PLAN := "res://resources/city/street_plan.json"


func _islands() -> Array[BlockFinder.Block]:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new(), false)
	var graph := StreetGraph.build(plan)
	var out: Array[BlockFinder.Block] = []
	for b: BlockFinder.Block in BlockFinder.find(graph, plan, GroundHeight.new()):
		if not b.island.is_empty():
			out.append(b)
	return out


func test_real_plan_has_islands_with_one_landmark() -> void:
	var islands := _islands()
	assert_true(islands.size() >= 10, "Inseln am Broadway: %d" % islands.size())
	var landmarks := 0
	for b: BlockFinder.Block in islands:
		assert_true(b.tip_angle < BlockIslands.MAX_TIP_DEG, "spitze Ecke")
		assert_true(b.area >= BlockIslands.MIN_AREA and b.area <= BlockIslands.MAX_AREA)
		if b.island == BlockIslands.LANDMARK:
			landmarks += 1
	assert_eq(landmarks, 1, "genau ein Wahrzeichen")


func test_model_by_area() -> void:
	assert_eq(BlockIslands.model_for(100.0), "insel_flach")
	assert_eq(BlockIslands.model_for(300.0), "insel_keil_s")
	assert_eq(BlockIslands.model_for(600.0), "insel_keil_m")
	assert_eq(BlockIslands.model_for(1500.0), "insel_trapez_m")
	assert_eq(BlockIslands.model_for(2000.0), "insel_trapez_l")


func test_rectangle_is_no_island() -> void:
	var b := BlockFinder.Block.new()
	b.polygon = PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(30, 30), Vector2(0, 30)])
	b.area = 900.0
	var blocks: Array[BlockFinder.Block] = [b]
	BlockIslands.classify(blocks, StreetGraph.new())
	assert_eq(b.island, "")
