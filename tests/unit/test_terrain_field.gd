extends "res://tests/test_case.gd"
## Height grid, brush and map format v2 (round trip saving/loading).

const TMP := "user://karten_test_b5"


func after_each() -> void:
	DirAccess.remove_absolute(TMP + "/karte.json")
	DirAccess.remove_absolute(TMP)


func _field() -> HeightField:
	return HeightField.create(Rect2(-100, -100, 400, 300))


func _map() -> MapData:
	var m := MapData.new()
	m.map_name = "Hang"
	m.size = Vector2(400, 300)
	m.bounds = Rect2(-100, -100, 400, 300)
	return m


func test_flat_field_is_flat_and_empty() -> void:
	var f := _field()
	assert_true(f.is_flat(), "neu = flach")
	assert_eq(TerrainCodec.encode(f), {}, "flach = leeres gelaende")
	assert_eq(f.height_at(12.3, -45.6), 0.0, "Höhe 0")


func test_brush_raise_smooth_flatten() -> void:
	var f := _field()
	var b := TerrainBrush.new()
	b.field = f
	b.radius = 40.0
	for i: int in 10:
		b.stamp(Vector2(50, 50))
	assert_true(f.height_at(50, 50) > 3.0, "gehoben")
	assert_eq(f.height_at(250, 150), 0.0, "weit weg unberührt")
	var peak := f.height_at(50, 50)
	b.mode = TerrainBrush.Mode.GLAETTEN
	for i: int in 5:
		b.stamp(Vector2(50, 50))
	assert_true(f.height_at(50, 50) < peak, "geglättet")
	b.mode = TerrainBrush.Mode.EBNEN
	b.target = 0.0
	b.strength = 4.0
	for i: int in 6:
		b.stamp(Vector2(50, 50))
	assert_true(absf(f.height_at(50, 50)) < 0.5, "eingeebnet")
	assert_false(f.dirty.is_empty(), "Kacheln gemerkt")


func test_water_and_soil_paint() -> void:
	var f := _field()
	var b := TerrainBrush.new()
	b.field = f
	b.mode = TerrainBrush.Mode.WASSER
	b.stamp(Vector2(0, 0))
	assert_true(f.is_water_at(0, 0), "Wasser")
	assert_true(f.height_at(0, 0) < 0.0, "Flussbett")
	b.mode = TerrainBrush.Mode.BODEN
	b.soil_kind = HeightField.Soil.WALD
	b.stamp(Vector2(100, 100))
	assert_eq(f.soil_at(100, 100), int(HeightField.Soil.WALD), "Wald")


func test_roundtrip_through_file() -> void:
	var f := _field()
	var b := TerrainBrush.new()
	b.field = f
	for i: int in 8:
		b.stamp(Vector2(30, 30))
	b.mode = TerrainBrush.Mode.WASSER
	b.stamp(Vector2(150, 100))
	var m := _map()
	m.terrain = TerrainCodec.encode(f)
	assert_true(MapStore.save_map(m, TMP), "gespeichert")
	var back := MapStore.load_map(TMP)
	assert_true(back != null, "geladen: %s" % str(MapStore.last_errors))
	assert_eq(back.version, 2, "Version 2 mit Gelände")
	var g := TerrainCodec.decode(back.terrain)
	assert_true(g != null, "dekodiert")
	assert_eq(g.cols, f.cols, "Spalten")
	assert_eq(g.water, f.water, "Wasser gleich")
	assert_eq(g.soil, f.soil, "Boden gleich")
	assert_eq(g.heights, f.heights, "Höhen gleich")


func test_flat_map_stays_version_one_and_bad_terrain_rejected() -> void:
	var m := _map()
	var d := MapCodec.to_dict(m)
	assert_eq(int(d["version"]), 1, "flach = Version 1")
	assert_false(d.has("gelaende"), "kein gelaende")
	d["gelaende"] = {"breite": 3, "tiefe": 3, "zelle": 8.0, "ursprung": [0, 0], "hoehe": "xx"}
	d["version"] = 2.0
	assert_false(MapValidator.validate(d).is_empty(), "kaputtes Gelände abgelehnt")


func test_generator_deterministic_and_bounded() -> void:
	var a := _field()
	var b := _field()
	var g := TerrainGenerator.new()
	g.start(a, {"seed": 7, "stadt": 0.0})
	g.finish()
	var g2 := TerrainGenerator.new()
	g2.start(b, {"seed": 7, "stadt": 0.0})
	g2.finish()
	assert_eq(a.heights, b.heights, "gleicher Seed = gleiches Gelände")
	assert_false(a.is_flat(), "nicht flach")
	assert_true(a.heights.size() == a.cols * a.rows, "Größe")
	var g3 := TerrainGenerator.new()
	var c := _field()
	g3.start(c, {"seed": 8, "stadt": 0.0})
	g3.finish()
	assert_true(c.heights != a.heights, "anderer Seed anders")


func test_generator_abandon_midrun() -> void:
	for i: int in 3:
		var f := HeightField.create(Rect2(-1500, -1000, 3000, 2000))
		var g := TerrainGenerator.new()
		g.start(f)
		g.abandon()
		assert_false(g.is_running(), "abgewartet")
