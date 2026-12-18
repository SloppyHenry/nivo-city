class_name TerrainSculpt
extends RefCounted
## Height brushes with stroke state: smooth (window grows with the radius), slope (start to
## current point), plateau (lifts only up to the start height), noise (fixed seed per stroke)
## and erosion. Kernels in Rust ([code]TerrainToolsNative[/code]), [TerrainSculptFallback]
## without the extension. [member TerrainBrush.dose] is the held time of a stamp in s.

const NATIVE := &"TerrainToolsNative"
## Smoothing share per second at strength 1.
const SMOOTH_RATE := 6.0
## Plateau: lift share per second at strength 1.
const PLATEAU_RATE := 3.0
## Noise amplitude in m at strength 1, and blend share per second.
const NOISE_AMP := 4.0
const NOISE_RATE := 6.0
## Erosion: brush passes per second at strength 1.
const EROSION_RATE := 20.0

## Heights at the stroke start (slope, plateau and noise work relative to it).
var base := PackedFloat32Array()
## Start point of the stroke (slope: upper/lower end).
var start := Vector2.ZERO
## Fixed per stroke: the noise pattern and the droplet paths.
var seed_value := 1
var _stamps := 0
var _slope_box := Rect2i()


## New stroke at [param p]: remembers the heights and draws a new seed.
func begin(f: HeightField, p: Vector2, new_seed: int = -1) -> void:
	base = f.heights.duplicate()
	start = p
	seed_value = new_seed if new_seed >= 0 else randi() % 1000000
	_stamps = 0
	_slope_box = Rect2i()


## One stamp of [param b] at [param p]; returns the changed cell range.
func stamp(b: TerrainBrush, p: Vector2, box: Rect2i) -> Rect2i:
	var f := b.field
	if base.size() != f.heights.size():
		begin(f, p)
	_stamps += 1
	var native := ClassDB.class_exists(NATIVE)
	var args := [Vector2i(f.cols, f.rows), f.origin, f.cell, _limits(), b.locked]
	match b.mode:
		TerrainBrush.Mode.GLAETTEN:
			var s := clampf(b.strength * b.dose * SMOOTH_RATE, 0.0, 1.0)
			f.heights = _call(native, &"smooth", [f.heights] + args + [p, b.radius, s])
		TerrainBrush.Mode.HANG:
			# Too short for a direction: keep the start state instead of flattening a disc.
			var far := start.distance_to(p) >= f.cell
			var args2 := [base] + args + [start, p, b.radius, 1.0]
			f.heights = _call(native, &"slope", args2) if far else base.duplicate()
			box = _slope_cells(f, p, b.radius)
		TerrainBrush.Mode.PLATEAU:
			var r := clampf(b.strength * b.dose * PLATEAU_RATE, 0.0, 1.0)
			f.heights = _call(
				native, &"plateau", [f.heights, base] + args + [p, b.radius, b.target, r]
			)
		TerrainBrush.Mode.RAUSCHEN:
			var amp := NOISE_AMP * b.strength
			var r := clampf(b.dose * NOISE_RATE, 0.0, 1.0)
			f.heights = _call(
				native, &"noise", [f.heights, base] + args + [p, b.radius, amp, seed_value, r]
			)
		TerrainBrush.Mode.EROSION:
			var s := b.strength * b.dose * EROSION_RATE
			var sd := seed_value * 7919 + _stamps
			f.heights = _call(native, &"erode", [f.heights, base] + args + [p, b.radius, s, sd])
	f.mark_range(box)
	return box


static func _limits() -> Vector2:
	return Vector2(HeightField.MIN_HEIGHT, HeightField.MAX_HEIGHT)


func _call(native: bool, fn: StringName, args: Array) -> PackedFloat32Array:
	if native:
		return Callable(ClassDB, &"class_call_static").callv([NATIVE, fn] + args)
	return TerrainSculptFallback.run(fn, args)


## Cell range of the slope band so far (grows with the stroke, so moved-away parts get redrawn).
func _slope_cells(f: HeightField, p: Vector2, half: float) -> Rect2i:
	var lo := f.cell_of(minf(start.x, p.x) - half, minf(start.y, p.y) - half) - Vector2i.ONE
	var hi := f.cell_of(maxf(start.x, p.x) + half, maxf(start.y, p.y) + half) + Vector2i(2, 2)
	var box := Rect2i(lo, hi - lo).intersection(Rect2i(0, 0, f.cols, f.rows))
	_slope_box = box if _slope_box.size.x <= 0 else _slope_box.merge(box)
	return _slope_box
