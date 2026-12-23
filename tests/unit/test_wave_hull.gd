extends "res://tests/test_case.gd"
## Boat hulls in the wave field ([WaveHull]) and the stern trail ([BoatTrail]).

const HULL := Vector3(8.0, 2.4, 0.6)


func after_each() -> void:
	WaterQuery.bodies.clear()


func _boat(at: Vector3) -> Node3D:
	var b := Node3D.new()
	b.set_meta(WaveHull.META, HULL)
	b.position = at
	return b


func _entry(body: Object, pos: Vector3, v: Vector3) -> WaterOccupants.Entry:
	var e := WaterOccupants.Entry.new()
	e.body = body
	e.pos = pos
	e.velocity = v
	e.immersion = 0.5
	e.level = 0.0
	return e


func _push(d: Array[Vector4]) -> Array[Vector4]:
	# Keel points: the push along the hull, not the stern dip behind it.
	var r := HULL.y * 0.5 * 0.6
	var half := HULL.x * 0.5 + 1e-3
	return d.filter(
		func(x: Vector4) -> bool:
			return x.w > 0.0 and is_equal_approx(x.z, r) and Vector2(x.x, x.y).length() <= half
	)


func test_push_is_spread_over_the_hull_length() -> void:
	var d := WaveHull.drops(Vector3.ZERO, Vector2(0, 1), HULL, 3.0)
	var keel := _push(d)
	assert_true(keel.size() >= 3, "mehrere Punkte entlang des Kiels: %d" % keel.size())
	var lo := INF
	var hi := -INF
	for k: Vector4 in keel:
		assert_almost_eq(k.x, 0.0, 1e-4, "auf der Kiellinie")
		lo = minf(lo, k.y)
		hi = maxf(hi, k.y)
	assert_almost_eq(hi - lo, HULL.x, 1e-3, "von Heck bis Bug")


func test_bow_wave_on_both_sides_ahead() -> void:
	var d := WaveHull.drops(Vector3.ZERO, Vector2(1, 0), HULL, 4.0)
	var bow := d.filter(func(x: Vector4) -> bool: return x.w < 0.0)
	assert_eq(bow.size(), 2, "Bugwelle links und rechts")
	assert_true((bow[0] as Vector4).y * (bow[1] as Vector4).y < 0.0, "beidseitig")
	assert_true((bow[0] as Vector4).x > HULL.x * 0.3, "vorne")


func test_standing_hull_has_no_bow_wave() -> void:
	var d := WaveHull.drops(Vector3.ZERO, Vector2(1, 0), HULL, 0.0)
	assert_true(d.all(func(x: Vector4) -> bool: return x.w > 0.0), "nur sanfter Druck")


func test_push_grows_with_speed_but_stays_clean_when_fast() -> void:
	var sum := func(v: float) -> float:
		var s := 0.0
		for x: Vector4 in WaveHull.drops(Vector3.ZERO, Vector2(1, 0), HULL, v):
			s += absf(x.w)
		return s
	assert_true(sum.call(4.0) > sum.call(1.0), "schneller drückt mehr")
	var fast: float = sum.call(20.0)
	assert_true(fast < sum.call(6.0) * 1.4, "über 6 m/s wächst es nur noch langsam: %f" % fast)
	for x: Vector4 in WaveHull.drops(Vector3.ZERO, Vector2(1, 0), HULL, 20.0):
		assert_true(absf(x.w) < 0.12, "kein Ausreißer bei hohem Tempo: %f" % x.w)


func test_bigger_hull_pushes_more() -> void:
	var a := 0.0
	var b := 0.0
	for x: Vector4 in WaveHull.drops(Vector3.ZERO, Vector2(1, 0), HULL, 3.0):
		a += absf(x.w)
	for x: Vector4 in WaveHull.drops(Vector3.ZERO, Vector2(1, 0), HULL * 2.0, 3.0):
		b += absf(x.w)
	assert_true(b > a, "größeres Schiff, stärkere Wellen")


func test_hull_slot_packs_into_field_uv() -> void:
	var g := WaveGrid.new(256, 32.0, 32)
	g.place(Vector2(0, 0))
	var slots := WaveHull.slot(Vector3(0, 0, 0), Vector2(1, 0), HULL)
	var p := g.pack_hulls(slots)
	assert_eq(p.size(), WaveHull.MOST * 2, "feste Länge für den Shader")
	assert_almost_eq(p[0].z, HULL.x * 0.5 / 32.0, 1e-4, "halbe Länge in uv")
	assert_almost_eq(p[1].x, 1.0, 1e-4, "Richtung bleibt")


func test_sources_route_hull_bodies() -> void:
	var b := _boat(Vector3.ZERO)
	var g := WaveGrid.new(256, 32.0, 32)
	g.place(Vector2.ZERO)
	var s := WaveSources.new()
	WaterQuery.bodies.report(b, Vector3.ZERO, Vector3(3, 0, 0), 0.5, 0.0)
	var d := s.gather(1.0 / 30.0, g)
	assert_eq(s.hulls.size(), 2, "ein Rumpf im Feld")
	assert_true(d.size() >= 5, "Rumpf statt runder Körper: %d" % d.size())
	b.free()


func test_trail_follows_stern_widens_and_fades() -> void:
	var b := _boat(Vector3.ZERO)
	var t := BoatTrail.new()
	var now := 0.0
	for i: int in 40:
		now += 0.05
		var pos := Vector3(now * 5.0, 0, 0)
		t.step(0.05, [_entry(b, pos, Vector3(5, 0, 0))], now)
	var band: Array = t.trails[b.get_instance_id()]
	assert_true(band.size() > 8, "Spur entsteht: %d" % band.size())
	var last := band[band.size() - 1] as Vector4
	assert_true(last.x < now * 5.0 - HULL.x * 0.4, "hinter dem Heck")
	assert_true(BoatTrail.width(1.0, 5.0) > BoatTrail.width(1.0, 0.0), "wird breiter")
	t.step(0.05, [], now + BoatTrail.LIFE + 0.1)
	assert_false(t.trails.has(b.get_instance_id()), "vergeht")
	t.free()
	b.free()


func test_trail_holds_far_from_any_field() -> void:
	var b := _boat(Vector3.ZERO)
	var t := BoatTrail.new()
	var far := Vector3(4000, 0, -3000)
	for i: int in 10:
		t.step(0.2, [_entry(b, far + Vector3(i, 0, 0), Vector3(5, 0, 0))], i * 0.2)
	assert_true(t.trails.has(b.get_instance_id()), "Spur unabhängig vom Wellenfeld")
	t.free()
	b.free()
