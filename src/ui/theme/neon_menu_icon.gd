@tool
class_name NeonMenuIcon
extends NeonVectorIcon
## Additional line icons for menus (main menu, settings); unknown ids fall back
## to [NeonVectorIcon].


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s <= 1.0:
		return
	var o := (size - Vector2(s, s)) * 0.5
	var c := tint
	var w := stroke
	match icon_id:
		&"folder":
			_poly(
				o,
				s,
				c,
				w,
				[[0.1, 0.28], [0.38, 0.28], [0.46, 0.38], [0.9, 0.38], [0.9, 0.8], [0.1, 0.8]],
				1
			)
		&"power":
			draw_arc(
				o + Vector2(s, s) * 0.5,
				s * 0.34,
				deg_to_rad(-55.0),
				deg_to_rad(235.0),
				20,
				c,
				w,
				true
			)
			_line(o, s, c, w, Vector4(0.5, 0.1, 0.5, 0.48))
		&"new_game":
			_draw_new_game(o, s, c, w)
		&"monitor":
			draw_rect(
				Rect2(o + Vector2(s * 0.1, s * 0.16), Vector2(s * 0.8, s * 0.52)), c, false, w, true
			)
			_line(o, s, c, w, Vector4(0.5, 0.68, 0.5, 0.82))
			_line(o, s, c, w, Vector4(0.3, 0.84, 0.7, 0.84))
		&"video":
			draw_arc(o + Vector2(s, s) * 0.5, s * 0.4, 0.0, TAU, 24, c, w, true)
			_poly(o, s, c, w, [[0.42, 0.32], [0.68, 0.5], [0.42, 0.68]], 2)
		&"speaker":
			_poly(
				o,
				s,
				c,
				w,
				[[0.12, 0.38], [0.28, 0.38], [0.48, 0.2], [0.48, 0.8], [0.28, 0.62], [0.12, 0.62]],
				2
			)
			draw_arc(o + Vector2(s * 0.48, s * 0.5), s * 0.18, -0.9, 0.9, 10, c, w, true)
			draw_arc(o + Vector2(s * 0.48, s * 0.5), s * 0.34, -0.9, 0.9, 12, c, w, true)
		&"keyboard":
			_draw_keyboard(o, s, c, w)
		&"pipette":
			_poly(o, s, c, w, [[0.2, 0.86], [0.14, 0.8], [0.5, 0.44], [0.56, 0.5]], 1)
			_line(o, s, c, w, Vector4(0.44, 0.38, 0.62, 0.56))
			draw_circle(o + Vector2(s * 0.7, s * 0.3), s * 0.13, c)
		&"top_view":
			draw_rect(
				Rect2(o + Vector2(s * 0.16, s * 0.16), Vector2(s * 0.68, s * 0.68)),
				c,
				false,
				w,
				true
			)
			_line(o, s, c, w, Vector4(0.5, 0.16, 0.5, 0.84))
			_line(o, s, c, w, Vector4(0.16, 0.5, 0.84, 0.5))
		&"phone":
			draw_rect(
				Rect2(o + Vector2(s * 0.3, s * 0.08), Vector2(s * 0.4, s * 0.84)), c, false, w, true
			)
			_line(o, s, c, w, Vector4(0.44, 0.8, 0.56, 0.8))
		&"close":
			_line(o, s, c, w * 1.2, Vector4(0.22, 0.22, 0.78, 0.78))
			_line(o, s, c, w * 1.2, Vector4(0.78, 0.22, 0.22, 0.78))
		&"reset":
			draw_arc(
				o + Vector2(s, s) * 0.5,
				s * 0.34,
				deg_to_rad(-60.0),
				deg_to_rad(250.0),
				20,
				c,
				w,
				true
			)
			_poly(o, s, c, w, [[0.62, 0.06], [0.74, 0.22], [0.56, 0.3]], 2)
		&"info":
			draw_arc(o + Vector2(s, s) * 0.5, s * 0.42, 0.0, TAU, 24, c, w, true)
			draw_circle(o + Vector2(s * 0.5, s * 0.3), s * 0.06, c)
			_line(o, s, c, w * 1.1, Vector4(0.5, 0.44, 0.5, 0.74))
		&"user":
			draw_arc(o + Vector2(s * 0.5, s * 0.34), s * 0.18, 0.0, TAU, 18, c, w, true)
			draw_arc(o + Vector2(s * 0.5, s * 0.95), s * 0.38, PI * 1.08, PI * 1.92, 16, c, w, true)
		&"globe":
			var m := o + Vector2(s, s) * 0.5
			draw_arc(m, s * 0.4, 0.0, TAU, 24, c, w, true)
			_line(o, s, c, w, Vector4(0.1, 0.5, 0.9, 0.5))
			draw_arc(m + Vector2(s * 0.42, 0.0), s * 0.56, PI * 0.73, PI * 1.27, 14, c, w, true)
			draw_arc(m - Vector2(s * 0.42, 0.0), s * 0.56, -PI * 0.27, PI * 0.27, 14, c, w, true)
		&"water":
			for y: float in [0.36, 0.62]:
				_poly(o, s, c, w, [[0.1, y], [0.3, y - 0.1], [0.5, y], [0.7, y - 0.1], [0.9, y]], 0)
		&"bus_stop":
			_line(o, s, c, w, Vector4(0.5, 0.5, 0.5, 0.92))
			_line(o, s, c, w, Vector4(0.34, 0.92, 0.66, 0.92))
			draw_arc(o + Vector2(s * 0.5, s * 0.3), s * 0.22, 0.0, TAU, 18, c, w, true)
			_line(o, s, c, w * 0.8, Vector4(0.42, 0.2, 0.42, 0.4))
			_line(o, s, c, w * 0.8, Vector4(0.58, 0.2, 0.58, 0.4))
			_line(o, s, c, w * 0.8, Vector4(0.42, 0.3, 0.58, 0.3))
		&"tree":
			_poly(o, s, c, w, [[0.5, 0.08], [0.84, 0.64], [0.16, 0.64]], 1)
			_line(o, s, c, w, Vector4(0.5, 0.64, 0.5, 0.92))
		&"back":
			_poly(o, s, c, w * 1.1, [[0.56, 0.2], [0.24, 0.5], [0.56, 0.8]], 0)
			_line(o, s, c, w * 1.1, Vector4(0.28, 0.5, 0.82, 0.5))
		&"bag":
			draw_rect(
				Rect2(o + Vector2(s * 0.18, s * 0.34), Vector2(s * 0.64, s * 0.54)),
				c,
				false,
				w,
				true
			)
			draw_arc(o + Vector2(s * 0.5, s * 0.34), s * 0.18, PI, TAU, 12, c, w, true)
		_:
			super._draw()


func _draw_new_game(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_rect(
		Rect2(o + Vector2(s * 0.12, s * 0.12), Vector2(s * 0.62, s * 0.62)), c, false, w, true
	)
	_line(o, s, c, w, Vector4(0.3, 0.32, 0.56, 0.32))
	_line(o, s, c, w, Vector4(0.3, 0.48, 0.48, 0.48))
	draw_circle(o + Vector2(s * 0.74, s * 0.74), s * 0.2, Color(c, 0.25))
	_line(o, s, c, w, Vector4(0.74, 0.62, 0.74, 0.86))
	_line(o, s, c, w, Vector4(0.62, 0.74, 0.86, 0.74))


func _draw_keyboard(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_rect(
		Rect2(o + Vector2(s * 0.06, s * 0.24), Vector2(s * 0.88, s * 0.52)), c, false, w, true
	)
	for row: int in 2:
		for i: int in 5:
			var p := o + Vector2(s * (0.18 + 0.16 * float(i)), s * (0.38 + 0.13 * float(row)))
			draw_rect(Rect2(p, Vector2(s * 0.06, s * 0.05)), c)
	_line(o, s, c, w, Vector4(0.3, 0.66, 0.7, 0.66))


## Line from (seg.x, seg.y) to (seg.z, seg.w), relative to the icon size.
func _line(o: Vector2, s: float, c: Color, w: float, seg: Vector4) -> void:
	draw_line(o + Vector2(seg.x, seg.y) * s, o + Vector2(seg.z, seg.w) * s, c, w, true)


## Polygon from relative points; [param mode]: 0 open line, 1 closed line, 2 filled.
func _poly(o: Vector2, s: float, c: Color, w: float, pts: Array, mode: int = 1) -> void:
	var arr := PackedVector2Array()
	for p: Array in pts:
		arr.append(o + Vector2(float(p[0]), float(p[1])) * s)
	if mode == 2:
		draw_colored_polygon(arr, c)
		return
	if mode == 1:
		arr.append(arr[0])
	draw_polyline(arr, c, w, true)
