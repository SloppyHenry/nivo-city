class_name TerrainSculptFallback
extends RefCounted
## Simple GDScript versions of the [TerrainSculpt] kernels for builds without the Rust
## extension. Same arguments as [code]TerrainToolsNative[/code]; slower and plainer
## (erosion only slumps steep steps, noise uses one octave).

const SLOPE_CORE := 0.6
const PLATEAU_CORE := 0.5
const TALUS := 0.7


static func run(fn: StringName, args: Array) -> PackedFloat32Array:
	var two := fn in [&"plateau", &"noise", &"erode"]
	var base: PackedFloat32Array = args[1] if two else PackedFloat32Array()
	var a := [args[0]] + args.slice(2) if two else args
	var f := HeightField.create(Rect2(a[2], Vector2(a[1]) * float(a[3])), a[3])
	var lim: Vector2 = a[4]
	var locked: PackedByteArray = a[5]
	f.heights = (a[0] as PackedFloat32Array).duplicate()
	match fn:
		&"smooth":
			_smooth(f, locked, a[6], a[7], a[8])
		&"slope":
			_slope(f, locked, a[6], a[7], a[8], a[9])
		&"plateau", &"noise":
			_toward(f, base, locked, fn, a.slice(6))
		&"erode":
			_slump(f, locked, a[6], a[7], a[8])
	for i: int in f.heights.size():
		f.heights[i] = clampf(f.heights[i], lim.x, lim.y)
	return f.heights


static func kernel(radius: float, cell: float) -> int:
	return clampi(roundi(radius / cell / 3.0), 1, 12)


static func _cells(f: HeightField, p: Vector2, r: float, locked: PackedByteArray) -> Array:
	var out := []
	var lo := f.cell_of(p.x - r, p.y - r)
	var hi := f.cell_of(p.x + r, p.y + r)
	for iz: int in range(maxi(lo.y, 0), mini(hi.y + 1, f.rows)):
		for ix: int in range(maxi(lo.x, 0), mini(hi.x + 1, f.cols)):
			var d := f.center_of(ix, iz).distance_to(p)
			var i := f.idx(ix, iz)
			if d <= r and (i >= locked.size() or locked[i] != 1):
				out.append(Vector3i(ix, iz, i))
	return out


static func _w(f: HeightField, c: Vector3i, p: Vector2, r: float, core: float) -> float:
	return 1.0 - smoothstep(core * r, r, f.center_of(c.x, c.y).distance_to(p))


static func _smooth(
	f: HeightField, locked: PackedByteArray, p: Vector2, r: float, s: float
) -> void:
	var src := f.heights.duplicate()
	var k := kernel(r, f.cell)
	for c: Vector3i in _cells(f, p, r, locked):
		var sum := 0.0
		for dz: int in range(-k, k + 1):
			for dx: int in range(-k, k + 1):
				sum += src[f.idx(c.x + dx, c.y + dz)]
		var avg := sum / float((2 * k + 1) * (2 * k + 1))
		f.heights[c.z] = lerpf(f.heights[c.z], avg, clampf(_w(f, c, p, r, 0.0) * s, 0.0, 1.0))


static func _slope(
	f: HeightField, locked: PackedByteArray, a: Vector2, b: Vector2, half: float, s: float
) -> void:
	var ha := f.height_at(a.x, a.y)
	var hb := f.height_at(b.x, b.y)
	var mid := (a + b) * 0.5
	for c: Vector3i in _cells(f, mid, a.distance_to(b) * 0.5 + half, locked):
		var q := f.center_of(c.x, c.y)
		var on := Geometry2D.get_closest_point_to_segment(q, a, b)
		var t := 0.0 if a.is_equal_approx(b) else a.distance_to(on) / a.distance_to(b)
		var w := 1.0 - smoothstep(SLOPE_CORE * half, half, q.distance_to(on))
		f.heights[c.z] = lerpf(f.heights[c.z], lerpf(ha, hb, t), clampf(w * s, 0.0, 1.0))


## Plateau ([param rest] = radius, target, rate) or noise (radius, amp, seed, rate).
static func _toward(
	f: HeightField, base: PackedFloat32Array, locked: PackedByteArray, fn: StringName, rest: Array
) -> void:
	var p: Vector2 = rest[0]
	var r: float = rest[1]
	var rate := clampf(float(rest[rest.size() - 1]), 0.0, 1.0)
	for c: Vector3i in _cells(f, p, r, locked):
		var q := f.center_of(c.x, c.y)
		if fn == &"plateau":
			var goal := lerpf(base[c.z], rest[2], _w(f, c, p, r, PLATEAU_CORE))
			if f.heights[c.z] < goal:
				f.heights[c.z] = minf(lerpf(f.heights[c.z], goal, rate), rest[2])
		else:
			var n := sin(q.x / 37.0 + float(rest[3])) * cos(q.y / 29.0 - float(rest[3]))
			var goal := base[c.z] + float(rest[2]) * n * _w(f, c, p, r, 0.35)
			if absf(goal - base[c.z]) > absf(f.heights[c.z] - base[c.z]):
				f.heights[c.z] = lerpf(f.heights[c.z], goal, rate)


static func _slump(f: HeightField, locked: PackedByteArray, p: Vector2, r: float, s: float) -> void:
	var src := f.heights.duplicate()
	var step := TALUS * f.cell
	for c: Vector3i in _cells(f, p, r, locked):
		var w := _w(f, c, p, r, 0.3) * clampf(0.25 * s, 0.0, 0.5)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var diff := src[c.z] - src[f.idx(c.x + d.x, c.y + d.y)]
			if absf(diff) > step:
				f.heights[c.z] -= (absf(diff) - step) * 0.25 * w * signf(diff)
