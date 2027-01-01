extends RefCounted
## The step of wave_step.gdshader on the CPU, same formula, for small fields in tests:
## damped wave equation, dry cells hold 0, a dry neighbour takes the own height (mirror edge),
## drops push down with a Gauss bell, waves fade out towards the field edge.

const EDGE_FADE := 0.06
const THROWN := 0.8
const SWALLOWED := 0.3

var n := 32
var h := PackedFloat32Array()
var prev := PackedFloat32Array()
## true = water.
var wet := PackedByteArray()
var speed := 0.45
var damping := 0.985
## Same as the shader: smoothing of the velocity (biharmonic) and breaking of high waves.
var smooth := WaveField.SMOOTH
var break_from := WaveField.BREAK_FROM
var break_full := WaveField.BREAK_FULL
var break_loss := WaveField.BREAK_LOSS
## Steady pushes fade where the water already stands high (the shader does).
var limit_push := true
## Smoothing only where all 12 cells within two steps are water (not at walls).
var smooth_inner := false
## Water as a neighbour sees it; empty = [member wet]. [method move] with the old reading
## fills it shifted, as the step shader did when the field moved.
var seen := PackedByteArray()
## Height of the wind's waves at a cell now, Callable(x, y) -> float: walls stop them too.
var wind := Callable()


func _init(size := 32) -> void:
	n = size
	h.resize(n * n)
	prev.resize(n * n)
	wet.resize(n * n)
	wet.fill(1)


func at(x: int, y: int) -> float:
	return h[y * n + x]


func _side(x: int, y: int, own: float) -> float:
	if x < 0 or y < 0 or x >= n or y >= n:
		return 0.0
	return h[y * n + x] if _seen(x, y) else own


## Laplace of [param f] at each wet cell; a dry or outside neighbour mirrors the own value.
func _lap(f: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n * n)
	for y: int in n:
		for x: int in n:
			var i := y * n + x
			if wet[i] == 0:
				continue
			var c := f[i]
			var sum := 0.0
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var a := x + o.x
				var b := y + o.y
				var inside := a >= 0 and b >= 0 and a < n and b < n and _seen(a, b)
				sum += f[b * n + a] if inside else c
			out[i] = sum - 4.0 * c
	return out


## All cells within two steps (manhattan) of (x, y) are water inside the field.
func _inner(x: int, y: int) -> bool:
	for dy: int in range(-2, 3):
		for dx: int in range(-2, 3):
			if absi(dx) + absi(dy) > 2:
				continue
			var a := x + dx
			var b := y + dy
			if a < 0 or b < 0 or a >= n or b >= n or wet[b * n + a] == 0:
				return false
	return true


func _seen(x: int, y: int) -> bool:
	return (seen[y * n + x] if not seen.is_empty() else wet[y * n + x]) == 1


## The field moves by [param s] whole cells (state follows, as the shader reads it at
## UV + shift); call before setting [member wet] for the new place. [param old_reading]: the
## neighbours' water test still at the state's place, as before the fix.
func move(s: Vector2i, old_reading := false) -> void:
	h = _shifted(h, s)
	prev = _shifted(prev, s)
	_old_shift = s if old_reading else Vector2i.ZERO


## Shift of the neighbours' water test in the next step (only with the old reading).
var _old_shift := Vector2i.ZERO


func _old_seen() -> void:
	seen = PackedByteArray()
	if _old_shift == Vector2i.ZERO:
		return
	seen.resize(n * n)
	for y: int in n:
		for x: int in n:
			var a := x + _old_shift.x
			var b := y + _old_shift.y
			var inside := a >= 0 and b >= 0 and a < n and b < n
			seen[y * n + x] = wet[b * n + a] if inside else 0
	_old_shift = Vector2i.ZERO


func _shifted(f: PackedFloat32Array, s: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n * n)
	for y: int in n:
		for x: int in n:
			var a := x + s.x
			var b := y + s.y
			if a >= 0 and b >= 0 and a < n and b < n:
				out[y * n + x] = f[b * n + a]
	return out


## What dry neighbours of (x, y) take off the wind's waves (wave_step.gdshader, side()), and
## what they swallow of the water's speed.
func _stopped(x: int, y: int) -> float:
	var sum := 0.0
	var wall := 0.0
	for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var a := x + o.x
		var b := y + o.y
		if a >= 0 and b >= 0 and a < n and b < n and not _seen(a, b):
			sum += float(wind.call(x, y)) - float(wind.call(a, b))
			wall = SWALLOWED
	return speed * sum * THROWN - wall * (h[y * n + x] - prev[y * n + x])


## Loss of one step at height [param v]: the damping, more where a wave grows too high.
func loss(v: float) -> float:
	return damping * (1.0 - break_loss * smoothstep(break_from, break_full, absf(v)))


## One step; [param drops] Vector4(x, y in cells, radius in cells (negative: a burst), strength).
func step(drops: Array[Vector4] = []) -> void:
	_old_seen()
	var next := PackedFloat32Array()
	next.resize(n * n)
	var bilap := PackedFloat32Array()
	bilap.resize(n * n)
	if smooth > 0.0:
		var q := PackedFloat32Array()
		q.resize(n * n)
		for i: int in n * n:
			q[i] = h[i] - prev[i]
		bilap = _lap(_lap(q))
		if smooth_inner:
			for y: int in n:
				for x: int in n:
					if not _inner(x, y):
						bilap[y * n + x] = 0.0
	for y: int in n:
		for x: int in n:
			var i := y * n + x
			if wet[i] == 0:
				continue
			var c := h[i]
			var sum := (
				_side(x + 1, y, c) + _side(x - 1, y, c) + _side(x, y + 1, c) + _side(x, y - 1, c)
			)
			var v := 2.0 * c - prev[i] + speed * (sum - 4.0 * c) - smooth * bilap[i]
			if wind.is_valid():
				v += _stopped(x, y)
			v *= loss(c)
			for d: Vector4 in drops:
				var off := (Vector2(x + 0.5, y + 0.5) - Vector2(d.x, d.y)) / absf(d.z)
				var with_h := 1.0
				if limit_push and d.z > 0.0 and -d.w * c > 0.0:
					with_h = 1.0 - smoothstep(0.3, 0.7, absf(c))
				v -= d.w * exp(-off.dot(off) * 2.0) * with_h
			var uv := Vector2(x + 0.5, y + 0.5) / n
			var e := minf(minf(uv.x, uv.y), minf(1.0 - uv.x, 1.0 - uv.y))
			next[i] = v * smoothstep(0.0, EDGE_FADE, e)
	prev = h
	h = next
