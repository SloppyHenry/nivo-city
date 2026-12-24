extends "res://tests/test_case.gd"
## Edges of the wave field on the game's own cells (6 cm): a stepped wall as the coarse mask
## draws it (0.63 m mask texels), a slanted wall and a moving held hull next to a wall. Small
## random disturbance, many steps: the finest ripples must die out, never grow.

const REF := preload("res://tests/helpers/wave_reference.gd")
const N := 64
## Cells per mask texel (0.63 m / 6 cm).
const STAIR := 10
const STEPS := 300


static func _stair(r: RefCounted) -> void:
	var wet: PackedByteArray = r.get("wet")
	for y: int in N:
		for x: int in N:
			# Diagonal wall drawn in whole mask texels: a staircase.
			if int(x / STAIR) + int(y / STAIR) < 4:
				wet[y * N + x] = 0
	r.set("wet", wet)


static func _slant(r: RefCounted) -> void:
	var wet: PackedByteArray = r.get("wet")
	for y: int in N:
		for x: int in N:
			if x < 20 + y / 3:
				wet[y * N + x] = 0
	r.set("wet", wet)


static func _noise(r: RefCounted, seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var h: PackedFloat32Array = r.get("h")
	var prev: PackedFloat32Array = r.get("prev")
	var wet: PackedByteArray = r.get("wet")
	for i: int in N * N:
		if wet[i] == 1:
			h[i] = rng.randf_range(-0.001, 0.001)
			prev[i] = h[i] + rng.randf_range(-0.0005, 0.0005)
	r.set("h", h)
	r.set("prev", prev)


## Size of the finest ripples: largest |Laplace of h| over the water.
static func fine(r: RefCounted) -> float:
	var h: PackedFloat32Array = r.get("h")
	var wet: PackedByteArray = r.get("wet")
	var top := 0.0
	for y: int in range(1, N - 1):
		for x: int in range(1, N - 1):
			var i := y * N + x
			if wet[i] == 0:
				continue
			var c := h[i]
			var s := 0.0
			for j: int in [i + 1, i - 1, i + N, i - N]:
				s += h[j] if wet[j] == 1 else c
			top = maxf(top, absf(s - 4.0 * c))
	return top


## Held hull (capsule, 3 m x 1.2 m) moving 1 m/s along a wall at [param gap] m.
static func _hull_step(r: RefCounted, base: PackedByteArray, t: float, gap: float) -> void:
	var cell := float(WaveField.FULL.y) / float(WaveField.FULL.x)
	var wet := base.duplicate()
	var h: PackedFloat32Array = r.get("h")
	var prev: PackedFloat32Array = r.get("prev")
	var mid := Vector2(fmod(1.5 + t * 1.0, N * cell - 3.0) + 1.5, 20 * cell + gap + 0.6)
	for y: int in N:
		for x: int in N:
			var o := Vector2(x + 0.5, y + 0.5) * cell - mid
			var a := clampf(o.x, -0.9, 0.9)
			if (o - Vector2(a, 0)).length() < 0.6:
				var i := y * N + x
				wet[i] = 0
				h[i] = 0.0
				prev[i] = 0.0
	r.set("wet", wet)
	r.set("h", h)
	r.set("prev", prev)


## Finest ripples at the end against the start, for one edge kind and setting.
static func growth(kind: String, smooth: float, inner: bool) -> float:
	var r: RefCounted = REF.new(N)
	r.set("smooth", smooth)
	r.set("smooth_inner", inner)
	if kind == "treppe":
		_stair(r)
	else:
		_slant(r)
	var base: PackedByteArray = (r.get("wet") as PackedByteArray).duplicate()
	_noise(r, 7)
	var start := fine(r)
	for i: int in STEPS:
		if kind == "rumpf":
			_hull_step(r, base, i * WaveField.STEP, 0.3)
		r.call("step")
	return fine(r) / maxf(start, 1e-9)


func test_edges_sweep() -> void:
	for kind: String in ["treppe", "schraeg", "rumpf"]:
		for smooth: float in [0.0, 0.0015, 0.002, 0.003]:
			for inner: bool in [false, true]:
				var g := growth(kind, smooth, inner)
				print("WELLEN RAND %s glatt=%.4f innen=%s wachstum=%s" % [kind, smooth, inner, String.num_scientific(g)])
