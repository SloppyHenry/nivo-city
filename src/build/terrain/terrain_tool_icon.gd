class_name TerrainToolIcon
extends Control
## Line icon of a terrain brush mode ([enum TerrainBrush.Mode]), drawn in a square.

const M := TerrainBrush.Mode

var mode := 0
var color := NeonPalette.UI_TEXT_DIM
var width := 1.1


func _init(p_mode: int, p_color: Color) -> void:
	mode = p_mode
	color = p_color
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := minf(size.x, size.y) * 0.62
	var o := (size - Vector2(s, s)) * 0.5
	var pts := _shape(mode)
	for line: PackedVector2Array in pts:
		var out := PackedVector2Array()
		for p: Vector2 in line:
			out.append(o + p * s)
		draw_polyline(out, color, width, true)


## Polylines in the unit square (y down) for [param m].
static func _shape(m: int) -> Array[PackedVector2Array]:
	return _shape_basic(m) if m <= M.WASSER_WEG else _shape_more(m)


static func _shape_basic(m: int) -> Array[PackedVector2Array]:
	match m:
		M.HEBEN:
			return [_hill(), _arrow(0.5, 0.5, 0.0)]
		M.SENKEN:
			return [PackedVector2Array([Vector2(0, 1), Vector2(1, 1)]), _arrow(0.5, 0.15, 0.75)]
		M.GLAETTEN:
			return [_wave(0.35, 0.18), PackedVector2Array([Vector2(0, 0.85), Vector2(1, 0.85)])]
		M.EBNEN:
			return [
				PackedVector2Array([Vector2(0, 0.6), Vector2(1, 0.6)]),
				PackedVector2Array([Vector2(0.2, 0.85), Vector2(0.8, 0.85)])
			]
		M.WASSER:
			return [_wave(0.35, 0.12), _wave(0.7, 0.12)]
		M.WASSER_WEG:
			return [_wave(0.5, 0.12), PackedVector2Array([Vector2(0.1, 0.1), Vector2(0.9, 0.9)])]
	return [_hill()]


static func _shape_more(m: int) -> Array[PackedVector2Array]:
	match m:
		M.BODEN:
			return [
				PackedVector2Array([Vector2(0, 0.9), Vector2(1, 0.9)]),
				PackedVector2Array([Vector2(0.25, 0.9), Vector2(0.2, 0.45)]),
				PackedVector2Array([Vector2(0.5, 0.9), Vector2(0.5, 0.3)]),
				PackedVector2Array([Vector2(0.75, 0.9), Vector2(0.8, 0.45)])
			]
		M.ANGLEICHEN:
			return [
				PackedVector2Array([Vector2(0, 0.55), Vector2(1, 0.55)]),
				_arrow(0.25, 0.1, 0.45),
				_arrow(0.75, 1.0, 0.65)
			]
		M.HANG:
			return [PackedVector2Array([Vector2(0, 0.95), Vector2(1, 0.25), Vector2(1, 0.95)])]
		M.PLATEAU:
			return [
				PackedVector2Array(
					[Vector2(0, 1), Vector2(0.25, 0.35), Vector2(0.75, 0.35), Vector2(1, 1)]
				)
			]
		M.RAUSCHEN:
			return [_zigzag()]
		M.EROSION:
			return [
				_hill(),
				PackedVector2Array([Vector2(0.5, 0.45), Vector2(0.42, 0.75)]),
				PackedVector2Array([Vector2(0.62, 0.6), Vector2(0.58, 0.85)])
			]
	return [_hill()]


static func _hill() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in 9:
		var t := float(i) / 8.0
		out.append(Vector2(t, 1.0 - sin(t * PI) * 0.4))
	return out


## Vertical arrow at x [param x] from y [param a] to y [param b] (head at b).
static func _arrow(x: float, a: float, b: float) -> PackedVector2Array:
	var d := signf(b - a) * 0.18
	return PackedVector2Array(
		[
			Vector2(x, a),
			Vector2(x, b),
			Vector2(x - 0.15, b - d),
			Vector2(x, b),
			Vector2(x + 0.15, b - d)
		]
	)


static func _wave(y: float, amp: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in 9:
		var t := float(i) / 8.0
		out.append(Vector2(t, y + sin(t * TAU) * amp))
	return out


static func _zigzag() -> PackedVector2Array:
	var ys: Array[float] = [0.8, 0.45, 0.7, 0.25, 0.6, 0.4, 0.75]
	var out := PackedVector2Array()
	for i: int in ys.size():
		out.append(Vector2(float(i) / (ys.size() - 1), ys[i]))
	return out
