extends "res://tests/test_case.gd"
## A boat circling in a small walled basin must not rock the wave field up: the CPU copy of the
## step ([code]wave_reference.gd[/code]) with the hull held still, 30 s of turning, then rest.

const REF := preload("res://tests/helpers/wave_reference.gd")
const HULL := Vector3(8.4, 3.15, 0.735)
## Basin and cell size (m); the step is scaled so waves keep their speed in m/s of the game.
const BASIN := 26.0
const CELL := 0.25
const RADIUS := 6.0
const SPEED := 3.0


func _game_step() -> float:
	var full := WaveField.FULL
	return WaveField.STEP * CELL / (float(full.y) / float(full.x))


func _ref() -> RefCounted:
	var n := int(BASIN / CELL)
	var r: RefCounted = REF.new(n)
	var wet: PackedByteArray = r.get("wet")
	for y: int in n:
		for x: int in n:
			if x < 2 or y < 2 or x >= n - 2 or y >= n - 2:
				wet[y * n + x] = 0
	r.set("wet", wet)
	return r


func _hold(r: RefCounted, pos: Vector2, dir: Vector2, base: PackedByteArray) -> void:
	var n: int = r.get("n")
	var wet := base.duplicate()
	var h: PackedFloat32Array = r.get("h")
	var prev: PackedFloat32Array = r.get("prev")
	for y: int in n:
		for x: int in n:
			var o := Vector2(x + 0.5, y + 0.5) * CELL - pos
			var a := clampf(o.dot(dir), -HULL.x * 0.5 + HULL.y * 0.5, HULL.x * 0.5 - HULL.y * 0.5)
			if (o - dir * a).length() < HULL.y * 0.5:
				var i := y * n + x
				wet[i] = 0
				h[i] = 0.0
				prev[i] = 0.0
	r.set("wet", wet)
	r.set("h", h)
	r.set("prev", prev)


func _drops(pos: Vector2, dir: Vector2, v: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var c := WaveSources.wave_speed(float(WaveField.FULL.y) / float(WaveField.FULL.x))
	for d: Vector4 in WaveHull.drops(
		Vector3(pos.x, 0, pos.y), dir, HULL, v, WaveSources.sonic(v, c)
	):
		out.append(
			Vector4(
				d.x / CELL, d.y / CELL, maxf(d.z / CELL, 1.0), d.w * _game_step() / WaveField.STEP
			)
		)
	return out


func _car(car: Node, pos: Vector2, vel: Vector2) -> Array[Vector4]:
	var src := WaveSources.new()
	src.wave_c = WaveSources.wave_speed(float(WaveField.FULL.y) / float(WaveField.FULL.x))
	var e := WaterOccupants.Entry.new()
	e.body = car
	e.pos = Vector3(pos.x, 0, pos.y)
	e.velocity = Vector3(vel.x, 0, vel.y)
	e.immersion = 0.5
	var out: Array[Vector4] = []
	src.moving(out, e, _game_step())
	var cells: Array[Vector4] = []
	for d: Vector4 in out:
		cells.append(
			Vector4(
				d.x / CELL, d.y / CELL, maxf(d.z / CELL, 1.0), d.w * _game_step() / WaveField.STEP
			)
		)
	return cells


func _peak(r: RefCounted) -> float:
	var top := 0.0
	for v: float in r.get("h") as PackedFloat32Array:
		top = maxf(top, absf(v))
	return top


func _circle(speed: float, car: Node = null) -> Vector3:
	var r := _ref()
	var base: PackedByteArray = (r.get("wet") as PackedByteArray).duplicate()
	var dt := _game_step()
	var mid := Vector2(BASIN, BASIN) * 0.5
	var top := 0.0
	var t := 0.0
	while t < 30.0:
		var ang := t * speed / RADIUS
		var pos := mid + Vector2(cos(ang), sin(ang)) * RADIUS
		var dir := Vector2(-sin(ang), cos(ang))
		if car == null:
			_hold(r, pos, dir, base)
		r.call("step", _drops(pos, dir, speed) if car == null else _car(car, pos, dir * speed))
		top = maxf(top, _peak(r))
		t += dt
	r.set("wet", base)
	var moving := _peak(r)
	for i: int in int(10.0 / dt):
		r.call("step")
	print(
		(
			"WELLEN KREIS %s v=%.1f hoch=%.3f fahrt_ende=%.3f ruhe=%.3f"
			% ["boot" if car == null else "auto", speed, top, moving, _peak(r)]
		)
	)
	return Vector3(top, moving, _peak(r))


func test_circling_boat_stays_low_and_settles() -> void:
	for v: float in [1.0, 1.3, 1.6, 3.0]:
		var c := _circle(v)
		assert_true(c.x < 1.0, "circling at %.1f m/s stays under 1 m" % v)
		assert_true(c.z < c.y * 0.5 + 0.01, "settles after stopping")


func test_circling_car_without_hull_stays_low() -> void:
	var car := Node.new()
	car.set_meta(WaveSources.SIZE_META, WaveSources.CAR_SIZE)
	for v: float in [1.0, 1.3, 2.0]:
		var c := _circle(v, car)
		assert_true(c.x < 1.0, "car at %.1f m/s stays under 1 m" % v)
	car.free()
