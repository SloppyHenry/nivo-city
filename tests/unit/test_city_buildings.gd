extends "res://tests/test_case.gd"
## GLB city buildings: islands and blocks, footprints in the block,
## no overlap, overhangs not in the roadway.

## Narrowest sidewalk (grid lane/street): nothing may stick out further.
const MIN_SIDEWALK := 3.0

static var _placements: Array[GlbPlacement] = []
static var _blocks: Array[BlockFinder.Block] = []


func _real() -> Array[GlbPlacement]:
	if _placements.is_empty():
		_placements = TestRealCity.placements()
		var plan := StreetPlanData.load_file(CityBuildings.PLAN, GroundHeight.new(), false)
		_blocks = BlockFinder.find(StreetGraph.build(plan), plan, GroundHeight.new())
	return _placements


func _square_block(size: float) -> BlockFinder.Block:
	var b := BlockFinder.Block.new()
	b.polygon = PackedVector2Array(
		[Vector2(0, 0), Vector2(size, 0), Vector2(size, size), Vector2(0, size)]
	)
	b.area = size * size
	b.area_name = "TÜRMEVIERTEL"
	return b


func test_block_planner_keeps_buildings_inside_and_apart() -> void:
	var blocks: Array[BlockFinder.Block] = [_square_block(40.0)]
	var rects := {
		"hochhaeuser/schlank": Rect2(-6, -6, 12, 12), "hochhaeuser/klein": Rect2(-5, -5, 10, 10)
	}
	var out := BlockBuildingPlanner.plan(blocks, rects, [] as Array[PackedVector2Array], 1)
	assert_true(out.size() >= 4, "mehrere Gebäude: %d" % out.size())
	var seen: Array[PackedVector2Array] = []
	for p: GlbPlacement in out:
		assert_true(GlbPlacement.outside_area(p.footprint, blocks[0].polygon) < 0.5, "im Block")
		assert_false(GlbPlacement.overlaps(p.footprint, seen), "keine Überlappung")
		assert_true(p.transform.basis.determinant() > 0.0, "nicht gespiegelt")
		seen.append(p.footprint)


func test_front_faces_the_street() -> void:
	var blocks: Array[BlockFinder.Block] = [_square_block(14.0)]
	var rects := {"hochhaeuser/schlank": Rect2(-6, -6, 12, 12)}
	var out := BlockBuildingPlanner.plan(blocks, rects, [] as Array[PackedVector2Array], 1)
	assert_eq(out.size(), 1)
	var front := -out[0].transform.basis.z
	var to_center := Vector3(7, 0, 7) - out[0].transform.origin
	assert_true(front.dot(to_center) < 0.0, "Front zeigt aus dem Block")


func test_island_fit_on_wedge() -> void:
	# wedge 15 × 30 m with Broadway edge (direction (−1, 2)) and tip at (0, 0).
	var b := BlockFinder.Block.new()
	var e := IslandPlanner.BROADWAY_DIR
	b.polygon = PackedVector2Array([Vector2.ZERO, e * 40.0, e * 40.0 + Vector2(-e.y, e.x) * 20.0])
	if Geometry2D.is_polygon_clockwise(b.polygon):
		b.polygon.reverse()
	b.island = "insel_keil_s"
	var foot := PackedVector2Array(
		[Vector2(0, 10), Vector2(5, 10), Vector2(10, 20), Vector2(0, 26)]
	)
	var p := IslandPlanner.fit(b, "insel_keil_s", foot, [] as Array[PackedVector2Array])
	if p == null:
		p = IslandPlanner.fit(b, "insel_keil_s", _mirror_x(foot), [] as Array[PackedVector2Array])
	assert_true(p != null, "Keil passt")


func test_real_city_has_islands_and_districts() -> void:
	var counts := {}
	for p: GlbPlacement in _real():
		counts[p.group] = int(counts.get(p.group, 0)) + 1
	assert_true(int(counts.get("broadway", 0)) >= 8, "Inselgebäude: %s" % counts)
	assert_true(int(counts.get("hochhaeuser", 0)) >= 100, "Hochhäuser: %s" % counts)
	assert_true(int(counts.get("wahrzeichen", 0)) >= 1, "Wahrzeichen: %s" % counts)


func test_real_city_no_overlap_and_no_road() -> void:
	var seen: Array[PackedVector2Array] = []
	var bad := 0
	for p: GlbPlacement in _real():
		if BlockBuildingPlanner.FIXED.has(p.group + "/" + p.model):
			seen.append(p.footprint)  # fixed landmarks stand outside of blocks
			continue
		if GlbPlacement.overlaps(p.footprint, seen) or not _inside_some_block(p.footprint, 0.0):
			bad += 1
		elif not _inside_some_block(_model_box(p), MIN_SIDEWALK):
			bad += 1
		seen.append(p.footprint)
	assert_eq(bad, 0, "Gebäude außerhalb Block/überlappend/Überstand in Fahrbahn")


## Whole model outline (AABB incl. signs) in world xz; for islands the
## footprint plus 2 m sign overhang (the AABB of a wedge would be too coarse).
func _model_box(p: GlbPlacement) -> PackedVector2Array:
	if p.group == IslandPlanner.GROUP:
		return Geometry2D.offset_polygon(p.footprint, 2.0)[0]
	var r := BuildingAssets.rect(p.group + "/" + p.model)
	return GlbPlacement.polygon_to_world(p.transform, BlockBuildingPlanner.rect_to_blender(r))


func _inside_some_block(poly: PackedVector2Array, grow: float) -> bool:
	var c := Vector2.ZERO
	for v: Vector2 in poly:
		c += v / poly.size()
	for b: BlockFinder.Block in _blocks:
		if b.outer or not Geometry2D.is_point_in_polygon(c, b.polygon):
			continue
		if GlbPlacement.outside_area(poly, b.polygon) < 0.5:
			return true
		for outer: PackedVector2Array in Geometry2D.offset_polygon(b.polygon, grow):
			if GlbPlacement.outside_area(poly, outer) < 0.5:
				return true
		return false
	return false


func _mirror_x(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v: Vector2 in poly:
		out.append(Vector2(-v.x, v.y))
	return out
