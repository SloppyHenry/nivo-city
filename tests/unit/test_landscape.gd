extends "res://tests/test_case.gd"
## Landscape generator: settings, a generated valley with rivers and lakes as water objects,
## the town core stays flat around kept streets and houses.


func test_settings_complete_and_pack() -> void:
	var old := LandscapeParams.complete({"seed": 4, "huegel": 0.9, "berge": 1.2, "taeler": 0.3})
	assert_eq(int(old["vorlage"]), LandscapeParams.HILL_TOWN, "alte Regler = Hügelstadt")
	assert_eq(float(old["relief"]), 1.2, "Berge werden Relief")
	var p := LandscapeParams.pack(LandscapeParams.preset(1, 9), Vector2(5, 6))
	if TerrainGenerator.available():
		var n: int = ClassDB.class_call_static(TerrainGenerator.NATIVE, &"param_count")
		assert_eq(p.size(), n, "so viele Werte wie Rust liest")
	assert_eq(p[0], 9.0, "Seed vorn")
	assert_eq(p[1], 1.0, "Vorlage Flusstal")


func test_valley_gets_rivers_and_flat_core() -> void:
	if not TerrainGenerator.available():
		return
	var f := HeightField.create(Rect2(-1000, -1000, 2000, 2000))
	var keep := PackedByteArray()
	keep.resize(f.cols * f.rows)
	for iz: int in range(110, 120):
		for ix: int in range(110, 140):
			keep[iz * f.cols + ix] = LandscapeKeep.HOUSE
	var g := TerrainGenerator.new()
	g.start(f, LandscapeParams.preset(1, 3), keep, Vector2.ZERO)
	g.finish()
	assert_false(f.waters.rivers.is_empty(), "Flüsse erzeugt")
	for r: PackedFloat32Array in f.waters.rivers:
		var levels := PackedFloat32Array()
		for i: int in range(4, r.size(), WaterSet.STRIDE):
			levels.append(r[i])
		assert_eq(WaterBed.monotone(levels), levels, "Spiegel fällt")
	var lo := INF
	var hi := -INF
	for i: int in keep.size():
		if keep[i] != 0:
			lo = minf(lo, f.heights[i])
			hi = maxf(hi, f.heights[i])
	assert_true(hi - lo < 0.05, "Kern flach: %.2f" % (hi - lo))
	assert_true(g.progress() >= 1.0, "Fortschritt voll")
