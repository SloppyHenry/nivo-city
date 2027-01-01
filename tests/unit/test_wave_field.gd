extends "res://tests/test_case.gd"
## Wave field logic ([WaveGrid], [WaveSources]): snapping to texels, the edge mask with
## separate water levels, packing of drops, and what bodies in the water set off.

const S := 5
const REF: GDScript = preload("res://tests/helpers/wave_reference.gd")


func after_each() -> void:
	WaterQuery.bodies.clear()
	WaveSources.clear_falls()


## Fake water samples on the mask grid: [param wet] decides per cell centre -> level or NaN.
func _samples(g: WaveGrid, focus: Vector2, wet: Callable) -> PackedFloat32Array:
	var pts := g.mask_points(focus)
	var out := PackedFloat32Array()
	for p: Vector2 in pts:
		var lv: float = wet.call(p)
		out.append_array([lv, lv - 1.0, 1.0 if not is_nan(lv) else 0.0, 0.0, 0.0])
	return out


func test_follow_snaps_to_whole_texels() -> void:
	var g := WaveGrid.new(256, 40.0, 64)
	g.place(Vector2(100.0, -50.0))
	assert_eq(g.shift, Vector2i.ZERO, "Start ohne Verschiebung")
	var t := g.texel()
	assert_almost_eq(fmod(absf(g.origin.x), t), 0.0, 1e-4, "Ursprung auf dem Raster")
	assert_false(g.follow(Vector2(100.0 + t * 0.3, -50.0)), "unter einem halben Texel ruht es")
	assert_true(g.follow(Vector2(100.0 + t * 3.0, -50.0 - t * 2.0)), "drei Texel weiter")
	assert_eq(g.shift, Vector2i(3, -2), "Verschiebung in ganzen Texeln")
	var mid := g.origin + Vector2.ONE * g.meters * 0.5
	assert_true(mid.distance_to(Vector2(100.0 + t * 3.0, -50.0 - t * 2.0)) < t, "Mitte folgt")


func test_uv_and_contains() -> void:
	var g := WaveGrid.new(128, 30.0, 32)
	g.place(Vector2.ZERO)
	assert_almost_eq(g.uv_of(Vector2.ZERO).x, 0.5, 0.01, "Mitte bei 0,5")
	assert_true(g.contains(Vector2(10, 10)), "innen")
	assert_false(g.contains(Vector2(16, 0)), "außen")
	assert_false(g.contains(Vector2(14.5, 0), 1.0), "Rand mit Abstand")


func test_mask_keeps_other_levels_out() -> void:
	var g := WaveGrid.new(256, 40.0, 64)
	var focus := Vector2(0, 0)
	g.place(focus)
	# Basin at 2 m in the west, lake at 0 m in the east, a 2 m dry wall between them.
	var wet := func(p: Vector2) -> float:
		if absf(p.x) < 1.0:
			return NAN
		return 0.0 if p.x > 0.0 else 2.0
	var bytes := g.build_mask(_samples(g, focus + Vector2(3, 0), wet), S, focus + Vector2(3, 0))
	assert_almost_eq(g.level, 0.0, 1e-4, "Pegel des nächsten Wassers")
	var n := g.mask_size
	var pts := g.mask_points(focus + Vector2(3, 0))
	var east := 0
	var west := 0
	for i: int in n * n:
		if bytes[i] == 255:
			if pts[i].x > 0.0:
				east += 1
			else:
				west += 1
	assert_true(east > n * n / 3, "See ist Wasser: %d" % east)
	assert_eq(west, 0, "Becken anderen Pegels ist Rand")


func test_mask_without_water_rests() -> void:
	var g := WaveGrid.new(128, 30.0, 32)
	g.place(Vector2.ZERO)
	var dry := func(_p: Vector2) -> float: return NAN
	g.build_mask(_samples(g, Vector2.ZERO, dry), S, Vector2.ZERO)
	assert_true(is_nan(g.level), "kein Wasser, kein Pegel")


func test_mask_rect_maps_field_into_mask() -> void:
	var g := WaveGrid.new(256, 40.0, 64)
	g.place(Vector2(7, 3))
	g.mask_points(Vector2(7, 3))
	var r := g.mask_rect()
	var mid := Vector2(0.5, 0.5) * Vector2(r.z, r.w) + Vector2(r.x, r.y)
	assert_true(mid.distance_to(Vector2(0.5, 0.5)) < 0.03, "Feldmitte in Maskenmitte: %s" % mid)
	assert_true(g.mask_stale(Vector2(7, 3) + Vector2(5, 0)), "5 m weiter braucht neue Maske")
	assert_false(g.mask_stale(Vector2(7, 3) + Vector2(1, 0)), "1 m nicht")


func test_pack_drops_outside_and_limit() -> void:
	var g := WaveGrid.new(256, 40.0, 64)
	g.place(Vector2.ZERO)
	var drops: Array[Vector4] = [Vector4(100, 0, 0.5, 1.0)]
	for i: int in 30:
		drops.append(Vector4(i * 0.5 - 7.0, 0, 0.5, 0.1))
	var p := g.pack(drops)
	assert_eq(p.size(), WaveGrid.MAX_DROPS, "außen weg, höchstens 16")
	assert_almost_eq(p[0].z, 0.5 / 40.0, 1e-5, "Radius in uv")


func _entry(
	v: Vector3, immersion := 0.5, under := false, body: Object = null
) -> WaterOccupants.Entry:
	var e := WaterOccupants.Entry.new()
	e.body = body if body != null else RefCounted.new()
	e.velocity = v
	e.immersion = immersion
	e.under = under
	return e


func test_faster_bodies_push_harder_and_bow() -> void:
	var src := WaveSources.new()
	var slow: Array[Vector4] = []
	var fast: Array[Vector4] = []
	src.moving(slow, _entry(Vector3(1, 0, 0)), WaveField.STEP)
	src.moving(fast, _entry(Vector3(4, 0, 0)), WaveField.STEP)
	assert_eq(slow.size(), 3, "Brust, Wellen links und rechts am Kopf")
	assert_eq(fast.size(), 3, "schnell ebenso")
	assert_true(fast[0].z < 0.25, "schmaler als ein Boot: %.2f" % fast[0].z)
	var car := RefCounted.new()
	car.set_meta(WaveSources.CAR_META, true)
	var wide: Array[Vector4] = []
	src.moving(wide, _entry(Vector3(4, 0, 0), 0.5, false, car), WaveField.STEP)
	assert_true(wide[0].z > fast[0].z * 2.0, "ein Auto zieht breiter")
	assert_true(fast[1].x > fast[0].x, "Bugwelle liegt vorn")
	assert_true(fast[1].w < 0.0, "Bugwelle hebt das Wasser")


func test_strokes_ring_where_the_hand_hits() -> void:
	var src := WaveSources.new()
	var g := WaveGrid.new()
	g.place(Vector2.ZERO)
	var body := Node.new()
	WaterQuery.bodies.report(body, Vector3.ZERO, Vector3(0, 0, 1), 0.9, 0.0)
	src.gather(WaveField.STEP, g)
	WaterQuery.bodies.stroke(body, PI * 0.5, [Vector4(0.1, 0.2, 1.0, 1.0)] as Array[Vector4])
	var hand := src.gather(WaveField.STEP, g)[0]
	assert_true(Vector2(hand.x, hand.y).distance_to(Vector2(1.0, -0.2)) < 0.01, "Ort: %s" % hand)
	assert_true(hand.z < 0.0 and hand.w > 0.04, "ein Stoß mit Schaum")
	assert_true(WaterQuery.bodies.entries()[0].strokes, "keine geratenen Züge mehr")
	body.free()


func test_standing_only_fine_rings() -> void:
	var src := WaveSources.new()
	var out: Array[Vector4] = []
	var e := _entry(Vector3.ZERO)
	for i: int in 90:
		src.moving(out, e, WaveField.STEP)
	assert_true(out.size() >= 1 and out.size() <= 4, "3 s stehen: wenige Ringe (%d)" % out.size())
	for d: Vector4 in out:
		assert_true(d.w <= WaveSources.FINE * 1.01, "nur feine Ringe")


func test_deep_diver_is_quiet() -> void:
	var src := WaveSources.new()
	var out: Array[Vector4] = []
	src.moving(out, _entry(Vector3(2, 0, 0), 2.0, true), WaveField.STEP)
	assert_eq(out.size(), 0, "tief unten keine Ringe")


func test_entering_bursts_by_fall_and_size() -> void:
	var src := WaveSources.new()
	var g := WaveGrid.new()
	g.place(Vector2.ZERO)
	WaterQuery.bodies.report(Node.new(), Vector3.ZERO, Vector3(0, -6, 0), 0.5, 0.0)
	var drops := src.gather(WaveField.STEP, g)
	assert_true(drops.size() >= 1, "Sprung gibt einen Stoß")
	assert_true(drops[0].w > WaveSources.SPLASH, "Fall verstärkt")
	src.burst(Vector3.ZERO, Vector3(0, -6, 0), WaveSources.CAR_SIZE)
	var car := src.gather(WaveField.STEP, g)
	assert_true(car[0].w > drops[0].w, "Auto stärker als Figur")


func test_waterfall_feet_ring_on_own_level() -> void:
	var src := WaveSources.new()
	var g := WaveGrid.new()
	g.place(Vector2.ZERO)
	g.level = 0.0
	WaveSources.falls.append(Vector4(2, 2, 3, 0.0))
	WaveSources.falls.append(Vector4(-2, 2, 3, 5.0))
	var drops := src.gather(WaveField.STEP, g)
	assert_eq(drops.size(), WaveSources.FALL_DROPS, "nur der Fall auf dem eigenen Pegel")


## Reference step on the CPU (same formula as the shader): with a wall 8 cells east of a drop,
## a point 3 cells before the wall sees the ring come back, which it does not without the wall.
func _east_sum(wall: bool) -> float:
	var ref: RefCounted = REF.new(48)
	if wall:
		for y: int in 48:
			for x: int in range(32, 48):
				ref.wet[y * 48 + x] = 0
	var drop: Array[Vector4] = [Vector4(24, 24, 1.5, 0.3)]
	ref.step(drop)
	var sum := 0.0
	for k: int in 40:
		ref.step()
		if k > 10:
			sum += absf(ref.at(29, 24))
	return sum


func test_reference_wall_reflects() -> void:
	var with_wall := _east_sum(true)
	var free := _east_sum(false)
	assert_true(
		with_wall > free * 1.3, "Mauer wirft zurück: mit=%.4f ohne=%.4f" % [with_wall, free]
	)


func test_reference_ring_spreads_and_fades() -> void:
	var ref: RefCounted = REF.new(48)
	var drop: Array[Vector4] = [Vector4(24, 24, 1.5, 0.3)]
	ref.step(drop)
	for k: int in 8:
		ref.step()
	var near_early := absf(ref.at(27, 24))
	var e1 := 0.0
	for v: float in ref.h:
		e1 += v * v
	for k: int in 200:
		ref.step()
	var e2 := 0.0
	for v: float in ref.h:
		e2 += v * v
	assert_true(near_early > 0.001, "Ring nach 8 Schritten 3 Zellen weit: %.4f" % near_early)
	assert_true(e2 < e1 * 0.1, "klingt ab")
