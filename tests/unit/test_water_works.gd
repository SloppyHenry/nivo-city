extends "res://tests/test_case.gd"
## Water structures: shore wall/quay, harbour basin, dam with lake, waterfalls; saving and
## loading (`gelaende.wasserbau`) and the map feature `wasserbau`.


## Sea in the west (−2 m), land rising to the east from x = 100 m.
func _shore() -> HeightField:
	var f := HeightField.create(Rect2(0, 0, 320, 256))
	for iz: int in f.rows:
		for ix: int in f.cols:
			var x := f.center_of(ix, iz).x
			f.heights[f.idx(ix, iz)] = -2.0 if x < 100.0 else (x - 100.0) * 0.05 + 0.5
			f.water[f.idx(ix, iz)] = 1 if x < 100.0 else 0
	return f


## Valley along z, floor rising 0.1 m per m to the north, steep sides.
func _valley() -> HeightField:
	var f := HeightField.create(Rect2(0, 0, 320, 480))
	for iz: int in f.rows:
		for ix: int in f.cols:
			var c := f.center_of(ix, iz)
			f.heights[f.idx(ix, iz)] = c.y * 0.1 + absf(c.x - 160.0) * 0.4
	return f


func _grid(f: HeightField, start: Vector2, n: int, step: float) -> PackedFloat32Array:
	var hs := PackedFloat32Array()
	for k: int in n:
		for j: int in n:
			hs.append(f.height_at(start.x + j * step, start.y + k * step))
	return hs


func test_kernel_present() -> void:
	assert_true(WorksBuild.available(), "WaterWorksNative geladen")


func test_quay_has_vertical_edge_flat_land_and_dredged_water() -> void:
	var f := _shore()
	var line := PackedVector2Array([Vector2(104, 40), Vector2(104, 200)])
	var d := WorksBuild.wall(f, "kai", line, 2.0)
	assert_eq(float(d["pegel"]), HeightField.SEA_LEVEL, "Pegel = Meer daneben")
	assert_almost_eq(float(d["krone"]), HeightField.SEA_LEVEL + 2.0, 0.001, "Krone 2 m drüber")
	f.waters.add_work(d)
	var start := Vector2(80, 100)
	var hs := WaterBed.carve(f, _grid(f, start, 25, 2.0), 25, start, 2.0)
	var row := 10 * 25
	assert_almost_eq(
		hs[row + 15], float(d["krone"]) - 0.1, 0.001, "6 m landeinwärts eben knapp unter der Krone"
	)
	assert_true(hs[row + 11] < -2.5, "vor der Kante ausgebaggert: %.2f" % hs[row + 11])
	# The mesh stays dredged one cell diagonal behind the line (no terrain in front of the
	# wall); the edge up to the land lies there, under the deck plate.
	assert_true(hs[row + 13] < -2.5, "Zelle an der Linie ausgebaggert: %.2f" % hs[row + 13])
	assert_true(hs[row + 14] - hs[row + 13] > 3.0, "senkrechte Kante statt Böschung")
	assert_true(f.waters.works.touches(Rect2(100, 100, 4, 4)))


func test_basin_opens_to_the_sea_and_is_water() -> void:
	var f := _shore()
	var poly := PackedVector2Array(
		[Vector2(96, 100), Vector2(160, 100), Vector2(160, 140), Vector2(96, 140)]
	)
	var d := WorksBuild.basin(f, poly, 2.0, 3.0)
	assert_false(d.is_empty(), "Becken am Meer")
	var open: PackedByteArray = d["offen"]
	assert_eq(open[3], 1, "Kante am Meer offen")
	assert_eq(open[1], 0, "Landkante mit Kai")
	f.waters.add_work(d)
	assert_true(f.is_water_at(140, 120), "im Becken Wasser")
	assert_almost_eq(f.water_height_at(140, 120), HeightField.SEA_LEVEL, 0.001)
	var inland := PackedVector2Array([Vector2(200, 100), Vector2(260, 100), Vector2(260, 140)])
	assert_true(WorksBuild.basin(f, inland, 2.0, 3.0).is_empty(), "ohne Anschluss kein Becken")


func test_dam_holds_lake_upstream_and_raises_body() -> void:
	var f := _valley()
	var d := WorksBuild.dam(f, Vector2(100, 200), Vector2(220, 200), 14.0, true)
	var cells: PackedInt32Array = d["zellen"]
	assert_true(cells.size() > 20, "See hinter der Mauer: %d Zellen" % cells.size())
	assert_almost_eq(float(d["krone"]) - float(d["pegel"]), WorksBuild.FREEBOARD, 0.01, "Freibord")
	f.waters.add_work(d)
	assert_true(f.is_water_at(160, 240), "oberhalb nass")
	assert_false(f.is_water_at(160, 160), "unterhalb trocken")
	var start := Vector2(150, 190)
	var raw := _grid(f, start, 11, 2.0)
	var hs := WaterBed.carve(f, raw.duplicate(), 11, start, 2.0)
	assert_almost_eq(hs[5 * 11 + 5], raw[5 * 11 + 5], 0.001, "Staumauer steht frei, Gelände bleibt")
	var back := WorksCodec.decode(WorksCodec.encode(f.waters.works), f)
	assert_eq(back.list[0]["zellen"] as PackedInt32Array, cells, "See nach Laden gleich")
	assert_true(bool(back.list[0]["strasse"]), "Straße bleibt")


func test_falls_found_and_set_by_hand() -> void:
	var f := HeightField.create(Rect2(0, 0, 400, 128))
	for iz: int in f.rows:
		for ix: int in f.cols:
			var x := f.center_of(ix, iz).x
			f.heights[f.idx(ix, iz)] = 30.0 if x > 200.0 else 10.0 + x * 0.01
	var r := WaterBed.river(f, PackedVector2Array([Vector2(380, 64), Vector2(20, 64)]), 10.0, 1.5)
	var found := WorksBuild.falls(r, 3.0)
	assert_true(found.size() >= 4 and found[3] == 1.0, "Geländestufe = Wasserfall")
	var flat := WaterBed.river(
		f, PackedVector2Array([Vector2(180, 64), Vector2(20, 64)]), 10.0, 1.5
	)
	var before := WorksBuild.falls(flat, 3.0).size()
	var cut := WorksBuild.set_fall(flat, 5, 3.0)
	assert_true(WorksBuild.falls(cut, 3.0).size() > before, "von Hand gesetzt")
	for i: int in range(1, cut.size() / 5):
		assert_true(cut[i * 5 + 4] <= cut[(i - 1) * 5 + 4], "Spiegel steigt nie")


func test_save_load_and_feature() -> void:
	var f := _shore()
	var plain := TerrainCodec.encode(f)
	assert_false(plain.has("wasserbau"), "ohne Bauwerke kein Schlüssel")
	f.waters.add_work(
		WorksBuild.wall(f, "mauer", PackedVector2Array([Vector2(104, 40), Vector2(104, 200)]), 1.5)
	)
	var d := TerrainCodec.encode(f)
	assert_true(d.has("wasserbau") and not d.has("gewaesser"), "nur wasserbau")
	var g := TerrainCodec.decode(d)
	assert_eq(g.waters.works.list.size(), 1, "geladen")
	assert_eq(g.waters.works.list[0]["punkte"], f.waters.works.list[0]["punkte"])
	assert_true(MapFeatures.used({"gelaende": d}).has(MapFeatures.WATER_WORKS), "Merkmal")
	assert_true(MapFeatures.KNOWN.has("wasserbau"))
	var bad := d.duplicate(true)
	bad["wasserbau"]["bauwerke"][0]["art"] = "turm"
	assert_true(TerrainCodec.decode(bad) == null, "unbekannte Art abgelehnt")


func test_map_codec_keeps_works() -> void:
	var f := _shore()
	var line := PackedVector2Array([Vector2(104, 40), Vector2(104, 200)])
	f.waters.add_work(WorksBuild.wall(f, "kai", line, 1.5))
	f.waters.add_work(WorksBuild.wall(f, "mauer", line, 1.5))
	line.clear()  # the tool clears its point list after finishing
	assert_eq((f.waters.works.list[0]["punkte"] as PackedVector2Array).size(), 2, "eigene Punkte")
	var poly := PackedVector2Array(
		[Vector2(96, 100), Vector2(160, 100), Vector2(160, 140), Vector2(96, 140)]
	)
	f.waters.add_work(WorksBuild.basin(f, poly, 2.0, 3.0))
	_check_round_trip(f, 3)
	var v := _valley()
	v.waters.add_work(WorksBuild.dam(v, Vector2(100, 200), Vector2(220, 200), 14.0, true))
	_check_round_trip(v, 1)


func _check_round_trip(f: HeightField, n: int) -> void:
	var m := MapData.new()
	m.map_name = "Wasserbau"
	m.terrain = TerrainCodec.encode(f)
	var text := MapStore.to_text(m)
	assert_true(text != "", "Validator: %s" % str(MapStore.last_errors))
	var d := MapCodec.to_dict(m)
	assert_true((d.get("gelaende", {}) as Dictionary).has("wasserbau"), "gelaende.wasserbau")
	assert_true((d.get("braucht", []) as Array).has("wasserbau"), "braucht: %s" % d.get("braucht"))
	var back := MapCodec.from_dict(JSON.parse_string(JSON.stringify(d)))
	var h := TerrainCodec.decode(back.terrain)
	assert_true(h != null and h.waters.works.list.size() == n, "nach Laden %d Bauwerke" % n)
