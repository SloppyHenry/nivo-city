extends "res://tests/test_case.gd"
## The wave field must not rock itself up: bodies circling in a small walled basin, on the CPU
## copy of the step ([code]wave_reference.gd[/code]). Cells are coarser than in the game, the
## step is scaled so waves keep the game's speed in m/s and pushes their strength per second.

const REF := preload("res://tests/helpers/wave_reference.gd")
const BASIN := 26.0
const CELL := 0.25
const RADIUS := 6.0
const SWIM_SECS := 30.0
const REST_SECS := 10.0

## The step as before this fix (for comparison prints).
static var today := false


static func game_step() -> float:
	var full := WaveField.FULL
	return WaveField.STEP * CELL / (float(full.y) / float(full.x))


## Walled basin of [constant BASIN] m; [param today] = the step without smoothing and breaking.
static func basin(today := false) -> RefCounted:
	var n := int(BASIN / CELL)
	var r: RefCounted = REF.new(n)
	var wet: PackedByteArray = r.get("wet")
	for y: int in n:
		for x: int in n:
			if x < 2 or y < 2 or x >= n - 2 or y >= n - 2:
				wet[y * n + x] = 0
	r.set("wet", wet)
	_apply(r, today)
	# One coarse step stands for several game steps: losses per step as over those.
	var k := game_step() / WaveField.STEP
	r.set("damping", pow(float(r.get("damping")), k))
	r.set("break_loss", 1.0 - pow(1.0 - float(r.get("break_loss")), k))
	return r


static func peak(r: RefCounted) -> float:
	var top := 0.0
	for v: float in r.get("h") as PackedFloat32Array:
		top = maxf(top, absf(v))
	return top


## Drops of a body of [param size] at [param pos] moving with [param vel], in cells.
static func body_drops(size: float, pos: Vector2, vel: Vector2) -> Array[Vector4]:
	var src := WaveSources.new()
	# A swimmer pushes unevenly: the same place gets the same push, so that runs compare.
	(src.get("_rng") as RandomNumberGenerator).seed = hash(pos)
	var e := WaterOccupants.Entry.new()
	var body := Node.new()
	body.set_meta(WaveSources.SIZE_META, size)
	e.body = body
	e.pos = Vector3(pos.x, 0, pos.y)
	e.velocity = Vector3(vel.x, 0, vel.y)
	e.immersion = 0.5
	var out: Array[Vector4] = []
	src.moving(out, e, game_step())
	body.free()
	var k := game_step() / WaveField.STEP
	var cells: Array[Vector4] = []
	for d: Vector4 in out:
		cells.append(Vector4(d.x / CELL, d.y / CELL, maxf(d.z / CELL, 1.0), d.w * k))
	return cells


## [param count] bodies of [param size] circling at [param speed] m/s for 30 s, then 10 s rest:
## (highest, at the stop, after the rest).
func circle(size: float, speed: float, count := 1) -> Vector3:
	var r := basin(today)
	var mid := Vector2(BASIN, BASIN) * 0.5
	var top := 0.0
	var t := 0.0
	while t < SWIM_SECS:
		var drops: Array[Vector4] = []
		for b: int in count:
			var ang := t * speed / RADIUS + TAU * b / count
			var rad := RADIUS - 1.5 * b
			var pos := mid + Vector2(cos(ang), sin(ang)) * rad
			drops.append_array(body_drops(size, pos, Vector2(-sin(ang), cos(ang)) * speed))
		r.call("step", drops)
		top = maxf(top, peak(r))
		t += game_step()
	var stop := peak(r)
	for i: int in int(REST_SECS / game_step()):
		r.call("step")
	print(
		(
			"WELLEN KREIS vorher=%s groesse=%.1f v=%.1f anzahl=%d hoch=%.3f halt=%.3f ruhe=%.3f"
			% [today, size, speed, count, top, stop, peak(r)]
		)
	)
	return Vector3(top, stop, peak(r))


func test_circling_car_stays_low_and_settles() -> void:
	today = true
	circle(WaveSources.CAR_SIZE, 2.0)
	today = false
	var c := circle(WaveSources.CAR_SIZE, 2.0)
	assert_true(c.x < 1.0, "car: under 1 m")
	assert_true(c.z < 0.15, "car: calm 10 s after stopping")


func test_four_swimmers_stay_low_and_settle() -> void:
	var c := circle(1.0, 1.2, 4)
	assert_true(c.x < 1.0, "swimmers: under 1 m")
	assert_true(c.z < 0.15, "swimmers: calm 10 s after stopping")


static func _apply(r: RefCounted, today: bool) -> void:
	if today:
		r.set("smooth", 0.0)
		r.set("break_loss", 0.0)
		r.set("limit_push", false)


## On the game's own cells and step: a jump ring at 0.5 s and 1 s, a swimmer's wake after 4 s.
static func marks(today: bool) -> PackedFloat32Array:
	var cell := float(WaveField.FULL.y) / float(WaveField.FULL.x)
	var r: RefCounted = REF.new(160)
	_apply(r, today)
	var drop: Array[Vector4] = [Vector4(80, 80, -0.45 / cell, 0.3)]
	var out := PackedFloat32Array()
	r.call("step", drop)
	var t := WaveField.STEP
	for until: float in [0.5, 1.0]:
		while t < until:
			r.call("step")
			t += WaveField.STEP
		out.append(peak(r))
	var w: RefCounted = REF.new(160)
	_apply(w, today)
	var pos := Vector2(1.5, 5.0)
	t = 0.0
	while t < 4.0:
		var ds: Array[Vector4] = []
		for d: Vector4 in body_drops(1.0, pos, Vector2(1.0, 0.0)):
			var k := WaveField.STEP / game_step()
			ds.append(Vector4(d.x * CELL / cell, d.y * CELL / cell, d.z * CELL / cell, d.w * k))
		w.call("step", ds)
		pos.x += WaveField.STEP
		t += WaveField.STEP
	out.append(peak(w))
	return out


func test_ring_and_wake_keep_their_height() -> void:
	var now := marks(false)
	var before := marks(true)
	print("WELLEN MARKEN heute=%s vorher=%s" % [now, before])
	for i: int in now.size():
		var allowed := 0.1 if i == 1 else 0.05
		assert_true(now[i] >= before[i] * (1.0 - allowed), "mark %d keeps its height" % i)


func test_finest_ripples_die_and_step_stays_stable() -> void:
	var r := basin()
	var n: int = r.get("n")
	var h: PackedFloat32Array = r.get("h")
	for y: int in range(10, 30):
		for x: int in range(10, 30):
			h[y * n + x] = 0.01 * (1.0 if (x + y) % 2 == 0 else -1.0)
	r.set("h", h)
	r.set("prev", h.duplicate())
	var start := peak(r)
	for i: int in 30:
		r.call("step")
	print("WELLEN SCHACHBRETT start=%.4f nach30=%.5f" % [start, peak(r)])
	assert_true(peak(r) < start * 0.2, "checkerboard fades within 30 steps")
	var c2 := 0.45
	var limit := 8.0 * c2 + 128.0 * WaveField.SMOOTH - 3.0
	assert_true(limit * WaveField.DAMPING <= 1.0, "stable: %.4f" % (limit * WaveField.DAMPING))
