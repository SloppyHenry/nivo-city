extends "res://tests/test_case.gd"
## A boat hull circling 30 s in a small walled basin does not rock the field up and settles
## after stopping; on the CPU copy of the step, with the hull's water held still as in the shader.

const CIRCLE := preload("res://tests/unit/test_wave_circle.gd")
const HULL := Vector3(8.4, 3.15, 0.735)
const CELL := CIRCLE.CELL


func _hold(r: RefCounted, pos: Vector2, dir: Vector2, base: PackedByteArray) -> void:
	var n: int = r.get("n")
	var wet := base.duplicate()
	var h: PackedFloat32Array = r.get("h")
	var prev: PackedFloat32Array = r.get("prev")
	var reach := HULL.x * 0.5 - HULL.y * 0.5
	for y: int in n:
		for x: int in n:
			var o := Vector2(x + 0.5, y + 0.5) * CELL - pos
			var a := clampf(o.dot(dir), -reach, reach)
			if (o - dir * a).length() < HULL.y * 0.5:
				var i := y * n + x
				wet[i] = 0
				h[i] = 0.0
				prev[i] = 0.0
	r.set("wet", wet)
	r.set("h", h)
	r.set("prev", prev)


func _drops(pos: Vector2, dir: Vector2, v: float, share: float) -> Array[Vector4]:
	var k := CIRCLE.game_step() / WaveField.STEP
	var out: Array[Vector4] = []
	for d: Vector4 in WaveHull.drops(Vector3(pos.x, 0, pos.y), dir, HULL, v, share):
		out.append(Vector4(d.x / CELL, d.y / CELL, maxf(d.z / CELL, 1.0), d.w * k))
	return out


## (highest, at the stop, 10 s after) for a boat at [param v] m/s; [param sonic] = weaker push
## near the field's wave speed ([method WaveSources.sonic]).
func _boat(v: float, sonic: bool) -> Vector3:
	var r: RefCounted = CIRCLE.basin()
	var base: PackedByteArray = (r.get("wet") as PackedByteArray).duplicate()
	var dt := CIRCLE.game_step()
	var c := WaveSources.wave_speed(float(WaveField.FULL.y) / float(WaveField.FULL.x))
	var share := WaveSources.sonic(v, c) if sonic else 1.0
	var mid := Vector2(CIRCLE.BASIN, CIRCLE.BASIN) * 0.5
	var top := 0.0
	var t := 0.0
	while t < CIRCLE.SWIM_SECS:
		var ang := t * v / CIRCLE.RADIUS
		var pos := mid + Vector2(cos(ang), sin(ang)) * CIRCLE.RADIUS
		var dir := Vector2(-sin(ang), cos(ang))
		_hold(r, pos, dir, base)
		r.call("step", _drops(pos, dir, v, share))
		top = maxf(top, CIRCLE.peak(r))
		t += dt
	r.set("wet", base)
	var stop: float = CIRCLE.peak(r)
	for i: int in int(CIRCLE.REST_SECS / dt):
		r.call("step")
	var rest: float = CIRCLE.peak(r)
	print("WELLEN BOOT v=%.1f sonic=%s hoch=%.3f halt=%.3f ruhe=%.3f" % [v, sonic, top, stop, rest])
	return Vector3(top, stop, rest)


func test_circling_boat_stays_low_and_settles() -> void:
	for v: float in [1.0, 1.3, 1.6, 3.0]:
		_boat(v, false)
		var b := _boat(v, true)
		assert_true(b.x < 1.0, "boat at %.1f m/s under 1 m" % v)
		assert_true(b.z < 0.15, "boat at %.1f m/s calm after 10 s" % v)
