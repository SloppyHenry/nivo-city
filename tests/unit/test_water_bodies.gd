extends "res://tests/test_case.gd"
## Water bodies (rivers and lakes as objects): level gradient, bed profile, lake fill,
## water queries and saving/loading in map format v2 (`gelaende.gewaesser`).

const TMP := "user://karten_test_wasser"


func after_each() -> void:
	DirAccess.remove_absolute(TMP + "/karte.json")
	DirAccess.remove_absolute(TMP)


## Hillside: 0 m in the west, rising 0.1 m per m to the east (60 m at x = 600).
func _hill() -> HeightField:
	var f := HeightField.create(Rect2(0, 0, 640, 256))
	for iz: int in f.rows:
		for ix: int in f.cols:
			f.heights[f.idx(ix, iz)] = maxf(f.center_of(ix, iz).x * 0.1 - 4.0, 0.0)
	return f


## Bowl around (128, 128) on a flat 12 m plateau, 8 m deep.
func _bowl() -> HeightField:
	var f := HeightField.create(Rect2(0, 0, 256, 256))
	for iz: int in f.rows:
		for ix: int in f.cols:
			var r := f.center_of(ix, iz).distance_to(Vector2(128, 128))
			f.heights[f.idx(ix, iz)] = 12.0 - 8.0 * maxf(1.0 - r / 70.0, 0.0)
	return f


func _river(f: HeightField) -> PackedFloat32Array:
	# Clicked from the valley uphill: the river must still flow downhill.
	return WaterBed.river(
		f, PackedVector2Array([Vector2(60, 120), Vector2(300, 140), Vector2(580, 110)]), 12.0, 2.0
	)


func test_native_kernel_present() -> void:
	assert_true(WaterBed.available(), "WaterNative geladen (tools/native_build.sh)")


func test_river_level_never_rises_and_follows_the_hill() -> void:
	var r := _river(_hill())
	var n := r.size() / WaterSet.STRIDE
	assert_true(n > 50, "Punkte alle 6 m: %d" % n)
	assert_true(r[0] > r[(n - 1) * WaterSet.STRIDE], "Quelle oben am Hang")
	for i: int in range(1, n):
		assert_true(r[i * 5 + 4] <= r[(i - 1) * 5 + 4], "Spiegel fällt nie (Punkt %d)" % i)
	assert_true(r[4] > 40.0, "Quelle hoch oben, nicht auf Meereshöhe: %.1f" % r[4])
	assert_true(r[(n - 1) * 5 + 4] >= TerrainTileMesher.WATER_LEVEL, "nie unter dem Meer")


func test_decoded_levels_are_made_monotone() -> void:
	var f := _hill()
	var d := {
		"art": "fluss", "punkte": [[0, 0, 10, 2, 5.0], [10, 0, 10, 2, 7.0], [20, 0, 10, 2, 3]]
	}
	var w := WaterCodec.decode([d], f)
	assert_true(w != null, "gelesen")
	assert_eq(w.rivers[0][9], 5.0, "Anstieg gekappt")
	assert_true(WaterCodec.decode([{"art": "fluss", "punkte": [[0, 0, -1, 2, 5]]}], f) == null)
	assert_true(WaterCodec.decode([{"art": "bach"}], f) == null, "unbekannte Art abgelehnt")


func test_bed_is_carved_smoothly_and_not_to_sea_level() -> void:
	var f := _hill()
	var r := _river(f)
	f.waters.add_river(r)
	var mid := (r.size() / WaterSet.STRIDE) / 2
	var p := Vector2(r[mid * 5], r[mid * 5 + 1])
	var t := f.cell_of(p.x, p.y) / HeightField.TILE
	assert_false(TerrainTileMesher.is_flat(f, t), "Flusskachel bekommt ein Mesh")
	var sub := WaterBed.fine_sub(f, t, 2)
	assert_eq(sub, WaterBed.RIVER_SUB, "feinere Stufe am Fluss")
	var n := HeightField.TILE * sub + 3
	var step := f.cell / sub
	var start := f.center_of(t.x * HeightField.TILE, t.y * HeightField.TILE) - Vector2(step, step)
	var hs := PackedFloat32Array()
	for k: int in n:
		for j: int in n:
			hs.append(f.height_at(start.x + j * step, start.y + k * step))
	var cut := WaterBed.carve(f, hs, n, start, step)
	var k0 := roundi((p.y - start.y) / step)
	var j0 := roundi((p.x - start.x) / step)
	var sole := cut[k0 * n + j0]
	var level := r[mid * 5 + 4]
	assert_true(absf(sole - (level - 2.0)) < 0.6, "Sohle %.2f unter Spiegel %.2f" % [sole, level])
	assert_true(sole > 10.0, "kein Graben bis auf Meereshöhe")
	var far := k0 + roundi(30.0 / step)
	if far < n:
		assert_almost_eq(cut[far * n + j0], hs[far * n + j0], 0.001, "30 m daneben unberührt")
	var max_jump := 0.0
	for k: int in range(maxi(k0 - 12, 0), mini(k0 + 12, n - 1)):
		max_jump = maxf(max_jump, absf(cut[(k + 1) * n + j0] - cut[k * n + j0]))
	assert_true(max_jump < 1.6, "Ufer ohne Treppe: größter Sprung %.2f m je 2 m" % max_jump)


func test_lake_fills_bowl_and_answers_queries() -> void:
	var f := _bowl()
	var fill := WaterBed.lake(f, Vector2(128, 128), 4.0 + 3.0)
	var cells: PackedInt32Array = fill["zellen"]
	assert_true(cells.size() > 20, "Zellen: %d" % cells.size())
	assert_eq(float(fill["pegel"]), 7.0, "Pegel wie gewünscht")
	f.waters.add_lake(f, Vector2(128, 128), 7.0, cells)
	assert_true(f.is_water_at(128, 128), "Mitte nass")
	assert_almost_eq(f.water_height_at(128, 128), 7.0, 0.001, "Wasserhöhe = Pegel")
	assert_false(f.is_water_at(10, 10), "Plateau trocken")
	assert_true(is_nan(f.water_height_at(10, 10)), "trocken = NAN")
	var over := WaterBed.lake(f, Vector2(128, 128), 30.0)
	assert_true(float(over["pegel"]) < 12.0, "Überlauf: Pegel unter den Rand gesenkt")
	assert_true((WaterBed.lake(f, Vector2(10, 10), 13.0)["zellen"] as PackedInt32Array).is_empty())


func test_river_queries_and_flat_terrain() -> void:
	var f := HeightField.create(Rect2(0, 0, 400, 200))
	var r := WaterBed.river(f, PackedVector2Array([Vector2(20, 100), Vector2(380, 100)]), 16.0, 2.0)
	f.waters.add_river(r)
	assert_false(f.is_flat(), "Fluss macht das Gelände nicht flach")
	assert_true(f.is_water_at(200, 103), "im Fluss")
	assert_false(f.is_water_at(200, 130), "am Ufer trocken")
	assert_almost_eq(f.water_height_at(200, 100), TerrainTileMesher.WATER_LEVEL, 0.01)
	assert_true(f.waters.remove_near(f, Vector2(200, 112), 30.0), "entfernt")
	assert_true(f.is_flat(), "wieder flach")


func test_save_and_load_keeps_bodies_and_old_maps_unchanged() -> void:
	var f := _bowl()
	var plain := TerrainCodec.encode(f)
	assert_false(plain.has("gewaesser"), "ohne Gewässer kein neuer Schlüssel")
	var r := WaterBed.river(f, PackedVector2Array([Vector2(20, 20), Vector2(230, 40)]), 10.0, 1.5)
	f.waters.add_river(r)
	var fill := WaterBed.lake(f, Vector2(128, 128), 7.0)
	f.waters.add_lake(f, Vector2(128, 128), float(fill["pegel"]), fill["zellen"])
	var m := MapData.new()
	m.map_name = "See"
	m.size = Vector2(256, 256)
	m.bounds = Rect2(0, 0, 256, 256)
	m.terrain = TerrainCodec.encode(f)
	assert_true(MapStore.save_map(m, TMP), "gespeichert")
	var back := MapStore.load_map(TMP)
	assert_true(back != null, "geladen: %s" % str(MapStore.last_errors))
	var g := TerrainCodec.decode(back.terrain)
	assert_eq(g.waters.rivers.size(), 1, "ein Fluss")
	assert_eq(g.waters.lakes.size(), 1, "ein See")
	assert_eq(g.waters.lakes[0]["zellen"], f.waters.lakes[0]["zellen"], "Seezellen gleich")
	for i: int in r.size():
		assert_almost_eq(g.waters.rivers[0][i], r[i], 0.002, "Flusswert %d" % i)
	assert_eq(TerrainCodec.decode(plain).waters.is_empty(), true, "alte Karte: keine Gewässer")
	var bad := back.terrain.duplicate()
	bad["gewaesser"] = [{"art": "see", "punkt": [1, "x"], "pegel": 3}]
	assert_true(TerrainCodec.decode(bad) == null, "kaputte Gewässer abgelehnt")
