extends "res://tests/test_case.gd"
## Map border (`rand`): codec and feature, the Rust terrain step that changes only the border
## strip and is undone through the history, the soft border, street exits and far scenery.

const NATIVE := &"MapEdgeNative"


func _neontal() -> MapData:
	return MapStore.load_map(MapSource.NEONTAL_DIR)


func _field() -> HeightField:
	var f := HeightField.create(Rect2(0.0, 0.0, 800.0, 800.0))
	for i: int in f.heights.size():
		f.heights[i] = 2.0 + float(i % 5) * 0.25
	return f


func test_codec_feature_and_old_maps() -> void:
	var m := _neontal()
	assert_false(MapCodec.to_dict(m).has(MapEdge.KEY), "Neontal ohne Rand")
	m.edge = {"art": "meer"}
	var d := MapCodec.to_dict(m)
	assert_eq(d[MapEdge.KEY], {"art": "meer", "breite": MapEdge.WIDTH})
	assert_true(MapFeatures.EDGE in (d["braucht"] as Array))
	assert_true(MapValidator.validate(d).is_empty(), str(MapValidator.validate(d)))
	var back := MapCodec.from_dict(JSON.parse_string(JSON.stringify(d)) as Dictionary)
	assert_eq(MapEdge.kind(back.edge), "meer")
	m.edge = {"art": ""}
	assert_false(MapCodec.to_dict(m).has(MapEdge.KEY), "„Wie bisher“ schreibt nichts")


func test_validator_refuses_unknown_kind() -> void:
	var d := MapCodec.to_dict(_neontal())
	d[MapEdge.KEY] = {"art": "wueste", "breite": 5.0}
	assert_eq(MapValidator.validate(d).size(), 2, str(MapValidator.validate(d)))


func test_step_changes_only_the_strip() -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	var f := _field()
	for kind: String in ["meer", "berge", "dunst"]:
		var shaped := MapEdge.shape(f, {"art": kind}, PackedByteArray(), 5)
		var changed := 0
		for iz: int in f.rows:
			for ix: int in f.cols:
				var i := f.idx(ix, iz)
				var d := (mini(mini(ix, f.cols - 1 - ix), mini(iz, f.rows - 1 - iz)) + 0.5) * f.cell
				if d >= MapEdge.WIDTH:
					assert_eq(shaped[i], f.heights[i], "%s innen gleich" % kind)
				elif shaped[i] != f.heights[i]:
					changed += 1
		assert_true(changed > 0, "%s ändert den Streifen" % kind)
	var sea := MapEdge.shape(f, {"art": "meer"}, PackedByteArray(), 5)
	assert_true(sea[f.idx(0, 50)] < HeightField.SEA_LEVEL, "Rand unter dem Meeresspiegel")


func test_step_is_one_undo_step() -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	var m := _neontal()
	var f := _field()
	m.terrain = TerrainCodec.encode(f)
	var history := BuildHistory.new()
	var before := MapState.capture(m)
	m.edge = MapEdge.stored({"art": "berge"})
	var shaped := HeightField.create(f.area(), f.cell)
	shaped.copy_from(f)
	shaped.heights = MapEdge.shape(f, m.edge, PackedByteArray(), m.start_seed)
	m.terrain = TerrainCodec.encode(shaped)
	history.record("Kartenrand: Berge", before, MapState.capture(m))
	MapState.restore(m, history.undo())
	assert_eq(m.edge, {}, "Rand zurück")
	assert_eq(TerrainCodec.decode(m.terrain).heights, f.heights, "Gelände zurück")
	MapState.restore(m, history.redo())
	assert_eq(MapEdge.kind(m.edge), "berge")


func test_soft_border() -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	var area := Rect2(0.0, 0.0, 1000.0, 1000.0)
	var free := MapEdge.guard(area, Vector2(500.0, 500.0), Vector2(10.0, 0.0))
	assert_eq(free["vel"], Vector2(10.0, 0.0))
	var near := MapEdge.guard(area, Vector2(995.0, 500.0), Vector2(10.0, 0.0))
	assert_true((near["vel"] as Vector2).x < 2.0, "bremst vor dem Rand")
	assert_almost_eq(float(near["warn"]), 1.0, 0.001)
	var out := MapEdge.guard(area, Vector2(1010.0, 500.0), Vector2(10.0, 0.0))
	assert_eq(out["pos"], Vector2(1000.0, 500.0), "nie über den Rand")


func test_exits_and_far_scenery() -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	var m := MapData.new()
	m.nodes = [
		{"id": 1, "x": 300.0, "z": 400.0, "y": 0.0}, {"id": 2, "x": 760.0, "z": 400.0, "y": 0.0}
	]
	m.segments = [{"id": 1, "a": 1, "b": 2, "class": "MAIN", "kind": "strasse", "points": []}]
	var area := Rect2(0.0, 0.0, 800.0, 800.0)
	var exits := MapEdge.exits(m, area)
	assert_eq(exits.size(), 1, "eine Ausfahrt nach Osten")
	assert_eq(exits[0]["pos"], Vector2(800.0, 400.0))
	var view := MapEdgeView.new()
	view.map = m
	view.area = area
	for kind: String in ["meer", "berge", "dunst"]:
		m.edge = {"art": kind}
		view.rebuild()
		assert_true(view.part_names().has("Ausfahrten"), kind)
		assert_true(view.part_names().size() >= 2, "%s: %s" % [kind, view.part_names()])
	m.edge = {}
	view.rebuild()
	assert_eq(view.part_names().size(), 0, "ohne Rand nichts")
	view.free()
