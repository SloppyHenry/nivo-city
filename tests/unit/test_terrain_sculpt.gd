extends "res://tests/test_case.gd"
## New height brushes (slope, plateau, noise, erosion), smoothing that scales with the
## radius, and time-dosed raising (native kernels and the GDScript fallback).


func _brush(mode: TerrainBrush.Mode) -> TerrainBrush:
	var b := TerrainBrush.new()
	b.field = HeightField.create(Rect2(0, 0, 512, 512))
	b.mode = mode
	b.radius = 60.0
	return b


func _spike(b: TerrainBrush) -> void:
	b.field.heights[b.field.idx(32, 32)] = 64.0


func _sum(f: HeightField) -> float:
	var s := 0.0
	for v: float in f.heights:
		s += v
	return s


func test_smooth_kernel_scales_with_radius() -> void:
	var small := _brush(TerrainBrush.Mode.GLAETTEN)
	var big := _brush(TerrainBrush.Mode.GLAETTEN)
	small.radius = 16.0
	big.radius = 120.0
	for b: TerrainBrush in [small, big]:
		_spike(b)
		b.dose = 1.0
		b.stamp(b.field.center_of(32, 32))
	assert_true(
		big.field.heights[big.field.idx(32, 32)] < small.field.heights[small.field.idx(32, 32)],
		"breiter Kern glättet stärker"
	)
	assert_true(
		big.field.heights[big.field.idx(36, 32)] > 0.0, "großer Pinsel reicht 4 Zellen weit"
	)
	assert_eq(small.field.heights[small.field.idx(36, 32)], 0.0, "kleiner Pinsel bleibt lokal")


func test_fallback_smooth_matches_native_idea() -> void:
	var f := HeightField.create(Rect2(0, 0, 512, 512))
	f.heights[f.idx(32, 32)] = 64.0
	var args := [f.heights, Vector2i(f.cols, f.rows), f.origin, f.cell, Vector2(-8, 300)]
	var out := TerrainSculptFallback.run(
		&"smooth", args + [PackedByteArray(), f.center_of(32, 32), 120.0, 1.0]
	)
	assert_true(out[f.idx(32, 32)] < 10.0, "Spitze abgetragen")
	assert_true(out[f.idx(35, 32)] > 0.0, "Nachbarn angehoben")
	assert_eq(TerrainSculptFallback.kernel(120.0, 8.0), 5, "Kern = Radius / 3 Zellen")


func test_slope_even_from_start_to_end() -> void:
	var b := _brush(TerrainBrush.Mode.HANG)
	var f := b.field
	b.radius = 40.0
	for i: int in f.heights.size():
		f.heights[i] = 30.0 if f.center_of(i % f.cols, i / f.cols).x > 400.0 else 0.0
	var a := Vector2(100, 256)
	var e := Vector2(440, 256)
	b.sculpt.begin(f, a)
	b.stamp(e.lerp(a, 0.5))
	b.stamp(e)
	var h1 := f.height_at(180, 256)
	var h2 := f.height_at(270, 256)
	var h3 := f.height_at(360, 256)
	assert_true(h1 < h2 and h2 < h3, "steigt gleichmäßig: %f %f %f" % [h1, h2, h3])
	assert_almost_eq(h2 - h1, h3 - h2, 1.0, "gleiches Gefälle")
	assert_eq(f.height_at(270, 60), 0.0, "außerhalb der Bahn unverändert")


func test_plateau_lifts_only_to_start_height() -> void:
	var b := _brush(TerrainBrush.Mode.PLATEAU)
	var f := b.field
	for i: int in f.heights.size():
		f.heights[i] = clampf((f.center_of(i % f.cols, i / f.cols).x - 200.0) * 0.2, 0.0, 40.0)
	var before := f.heights.duplicate()
	b.sculpt.begin(f, Vector2(300, 256))
	b.target = f.height_at(300, 256)
	b.dose = 0.2
	for i: int in 30:
		b.stamp(Vector2(256, 256))
	var lower := 0
	for i: int in f.heights.size():
		if f.heights[i] < before[i] - 0.0001:
			lower += 1
	assert_eq(lower, 0, "senkt nie")
	assert_almost_eq(f.height_at(240, 256), b.target, 0.6, "Kern erreicht die Zielhöhe")
	assert_true(f.height_at(400, 256) > b.target + 5.0, "Höheres bleibt")


func test_noise_fixed_seed_and_no_stacking() -> void:
	var a := _brush(TerrainBrush.Mode.RAUSCHEN)
	var c := _brush(TerrainBrush.Mode.RAUSCHEN)
	for b: TerrainBrush in [a, c]:
		b.sculpt.begin(b.field, Vector2(256, 256), 42)
		b.dose = 1.0
		b.stamp(Vector2(256, 256))
	assert_eq(a.field.heights, c.field.heights, "gleicher Seed = gleiches Muster")
	var once := a.field.heights.duplicate()
	a.stamp(Vector2(256, 256))
	assert_eq(a.field.heights, once, "kein Aufschaukeln im selben Strich")
	assert_false(a.field.is_flat(), "uneben")


func test_erosion_changes_slope_within_limits() -> void:
	var b := _brush(TerrainBrush.Mode.EROSION)
	var f := b.field
	for i: int in f.heights.size():
		var d := f.center_of(i % f.cols, i / f.cols).distance_to(Vector2(256, 256))
		f.heights[i] = maxf(0.0, 80.0 - d * 0.6)
	var before := f.heights.duplicate()
	b.locked.resize(f.heights.size())
	b.locked[f.idx(32, 30)] = 1
	b.sculpt.begin(f, Vector2(256, 256), 3)
	b.dose = 0.1
	for i: int in 10:
		b.stamp(Vector2(256, 256))
	var changed := 0
	for i: int in f.heights.size():
		assert_true(
			f.heights[i] >= HeightField.MIN_HEIGHT and f.heights[i] <= HeightField.MAX_HEIGHT
		)
		if absf(f.heights[i] - before[i]) > 0.01:
			changed += 1
	assert_true(changed > 10, "Erosion verändert den Hang (%d Zellen)" % changed)
	assert_eq(f.heights[f.idx(32, 30)], before[f.idx(32, 30)], "gesperrte Zelle bleibt")
	assert_eq(f.heights[f.idx(2, 2)], before[f.idx(2, 2)], "außerhalb unverändert")


func test_raise_dosed_by_time_not_by_mouse_speed() -> void:
	var slow := _brush(TerrainBrush.Mode.HEBEN)
	var fast := _brush(TerrainBrush.Mode.HEBEN)
	var still := _brush(TerrainBrush.Mode.HEBEN)
	var a := Vector2(150, 256)
	var e := Vector2(350, 256)
	for pair: Array in [[slow, 60], [fast, 10]]:
		var s := TerrainStroke.new()
		s.brush = pair[0]
		s.begin(a)
		for i: int in pair[1]:
			s.tick(a.lerp(e, float(i + 1) / pair[1]), 1.0 / float(pair[1]))
	var hold := TerrainStroke.new()
	hold.brush = still
	hold.begin(a)
	for i: int in 30:
		hold.tick(a, 1.0 / 30.0)
	var s1 := _sum(slow.field)
	var s2 := _sum(fast.field)
	assert_almost_eq(
		s1, s2, s1 * 0.03, "gleiche Zeit = gleiche Menge (langsam %f, schnell %f)" % [s1, s2]
	)
	assert_almost_eq(_sum(still.field), s1, s1 * 0.03, "Stillhalten hebt weiter")
	assert_true(still.field.height_at(a.x, a.y) > 3.0, "gehaltene Stelle wächst")
