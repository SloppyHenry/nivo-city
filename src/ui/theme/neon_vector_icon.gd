@tool
class_name NeonVectorIcon
extends Control
## Crisp vector-line neon icons drawn natively with antialiasing for the glass HUD.
## All colors come from [NeonPalette] passed in by callers.

var icon_id: StringName = &"home"
var tint: Color = NeonPalette.NEON_CYAN
var stroke: float = 1.25


func _init(
	id: StringName = &"home",
	col: Color = NeonPalette.NEON_CYAN,
	side: float = 12.0,
	width: float = 1.2
) -> void:
	icon_id = id
	tint = col
	stroke = width
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_icon(id: StringName, col: Color) -> void:
	icon_id = id
	tint = col
	queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s <= 1.0:
		return
	var o := (size - Vector2(s, s)) * 0.5
	var c := tint
	var w := stroke
	match icon_id:
		&"skyline":
			_draw_skyline(o, s, c, w)
		&"coins":
			_draw_coins(o, s, c, w)
		&"people":
			_draw_people(o, s, c, w)
		&"home":
			_draw_home(o, s, c, w)
		&"map":
			_draw_map(o, s, c, w)
		&"chart":
			_draw_chart(o, s, c, w)
		&"gear":
			_draw_gear(o, s, c, w)
		&"sun":
			_draw_sun(o, s, c, w)
		&"pause":
			draw_rect(Rect2(o + Vector2(s * 0.24, s * 0.18), Vector2(s * 0.18, s * 0.64)), c)
			draw_rect(Rect2(o + Vector2(s * 0.58, s * 0.18), Vector2(s * 0.18, s * 0.64)), c)
		&"play":
			draw_colored_polygon(
				PackedVector2Array(
					[
						o + Vector2(s * 0.26, s * 0.18),
						o + Vector2(s * 0.82, s * 0.50),
						o + Vector2(s * 0.26, s * 0.82)
					]
				),
				c
			)
		&"ffwd":
			draw_colored_polygon(
				PackedVector2Array(
					[
						o + Vector2(s * 0.12, s * 0.22),
						o + Vector2(s * 0.50, s * 0.50),
						o + Vector2(s * 0.12, s * 0.78)
					]
				),
				c
			)
			draw_colored_polygon(
				PackedVector2Array(
					[
						o + Vector2(s * 0.50, s * 0.22),
						o + Vector2(s * 0.88, s * 0.50),
						o + Vector2(s * 0.50, s * 0.78)
					]
				),
				c
			)
		&"cube":
			_draw_cube(o, s, c, w)
		&"rotate":
			_draw_rotate(o, s, c, w)
		&"move":
			_draw_move(o, s, c, w)
		&"zoom_in":
			_draw_zoom(o, s, c, w, 1)
		&"zoom_out":
			_draw_zoom(o, s, c, w, -1)
		&"search":
			_draw_zoom(o, s, c, w, 0)
		&"sofa":
			_draw_sofa(o, s, c, w)
		&"picture":
			_draw_picture(o, s, c, w)
		&"leaf":
			_draw_leaf(o, s, c, w)
		&"bulb":
			_draw_bulb(o, s, c, w)
		&"door":
			_draw_door(o, s, c, w)
		&"wall":
			_draw_wall(o, s, c, w)
		&"half_wall":
			_draw_half_wall(o, s, c, w)
		&"floor":
			_draw_floor(o, s, c, w)
		&"sparkle":
			_draw_sparkle(o, s, c, w)
		&"road":
			_draw_road(o, s, c, w)
		&"district":
			_draw_grid_all(o, s, c, w)
		&"terrain":
			_draw_terrain(o, s, c, w)
		&"water":
			IconGlyphs.draw_on(self, &"water", o, s, c, w)
		&"flag":
			_draw_flag(o, s, c, w)
		&"cursor":
			_draw_cursor(o, s, c)
		&"trash":
			_draw_trash(o, s, c, w)
		&"layers":
			_draw_layers(o, s, c, w)
		&"grid_all":
			_draw_grid_all(o, s, c, w)
		&"heart":
			_draw_heart(o, s, c, w, false)
		&"heart_fill":
			_draw_heart(o, s, c, w, true)
		&"undo":
			_draw_undo(o, s, c, w, false)
		&"redo":
			_draw_undo(o, s, c, w, true)
		&"save":
			_draw_save(o, s, c, w)
		&"check":
			draw_line(
				o + Vector2(s * 0.16, s * 0.54), o + Vector2(s * 0.42, s * 0.78), c, w * 1.2, true
			)
			draw_line(
				o + Vector2(s * 0.42, s * 0.78), o + Vector2(s * 0.84, s * 0.24), c, w * 1.2, true
			)
		&"chevron_l":
			draw_line(
				o + Vector2(s * 0.66, s * 0.20), o + Vector2(s * 0.34, s * 0.50), c, w * 1.2, true
			)
			draw_line(
				o + Vector2(s * 0.34, s * 0.50), o + Vector2(s * 0.66, s * 0.80), c, w * 1.2, true
			)
		&"chevron_r":
			draw_line(
				o + Vector2(s * 0.34, s * 0.20), o + Vector2(s * 0.66, s * 0.50), c, w * 1.2, true
			)
			draw_line(
				o + Vector2(s * 0.66, s * 0.50), o + Vector2(s * 0.34, s * 0.80), c, w * 1.2, true
			)
		_:
			_draw_cube(o, s, c, w)


func _draw_skyline(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_rect(Rect2(o + Vector2(s * 0.10, s * 0.48), Vector2(s * 0.22, s * 0.38)), c, false, w)
	draw_rect(Rect2(o + Vector2(s * 0.36, s * 0.20), Vector2(s * 0.28, s * 0.66)), c, false, w)
	draw_line(o + Vector2(s * 0.50, s * 0.08), o + Vector2(s * 0.50, s * 0.20), c, w, true)
	draw_rect(Rect2(o + Vector2(s * 0.68, s * 0.38), Vector2(s * 0.22, s * 0.48)), c, false, w)
	draw_line(o + Vector2(s * 0.06, s * 0.88), o + Vector2(s * 0.94, s * 0.88), c, w, true)


func _draw_coins(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_arc(o + Vector2(s * 0.50, s * 0.32), s * 0.28, 0.0, TAU, 16, c, w, true)
	draw_arc(o + Vector2(s * 0.50, s * 0.54), s * 0.28, 0.2, PI - 0.2, 12, c, w, true)
	draw_arc(o + Vector2(s * 0.50, s * 0.72), s * 0.28, 0.2, PI - 0.2, 12, c, w, true)


func _draw_people(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_circle(o + Vector2(s * 0.38, s * 0.32), s * 0.14, c)
	draw_arc(o + Vector2(s * 0.38, s * 0.78), s * 0.24, PI, TAU, 12, c, w, true)
	draw_circle(o + Vector2(s * 0.68, s * 0.38), s * 0.11, Color(c, 0.75))
	draw_arc(o + Vector2(s * 0.68, s * 0.78), s * 0.18, PI, TAU, 10, Color(c, 0.75), w, true)


func _draw_home(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_line(o + Vector2(s * 0.14, s * 0.48), o + Vector2(s * 0.50, s * 0.16), c, w, true)
	draw_line(o + Vector2(s * 0.50, s * 0.16), o + Vector2(s * 0.86, s * 0.48), c, w, true)
	draw_rect(Rect2(o + Vector2(s * 0.24, s * 0.46), Vector2(s * 0.52, s * 0.38)), c, false, w)


func _draw_map(o: Vector2, s: float, c: Color, w: float) -> void:
	var pts := PackedVector2Array(
		[
			o + Vector2(s * 0.12, s * 0.24),
			o + Vector2(s * 0.38, s * 0.16),
			o + Vector2(s * 0.62, s * 0.24),
			o + Vector2(s * 0.88, s * 0.16),
			o + Vector2(s * 0.88, s * 0.76),
			o + Vector2(s * 0.62, s * 0.84),
			o + Vector2(s * 0.38, s * 0.76),
			o + Vector2(s * 0.12, s * 0.84),
		]
	)
	draw_polyline(pts, c, w, true)
	draw_line(pts[7], pts[0], c, w, true)
	draw_line(pts[1], pts[6], c, w * 0.8, true)
	draw_line(pts[2], pts[5], c, w * 0.8, true)


func _draw_chart(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_line(o + Vector2(s * 0.20, s * 0.82), o + Vector2(s * 0.20, s * 0.52), c, w * 1.4, true)
	draw_line(o + Vector2(s * 0.44, s * 0.82), o + Vector2(s * 0.44, s * 0.30), c, w * 1.4, true)
	draw_line(o + Vector2(s * 0.68, s * 0.82), o + Vector2(s * 0.68, s * 0.44), c, w * 1.4, true)
	draw_line(o + Vector2(s * 0.86, s * 0.82), o + Vector2(s * 0.86, s * 0.18), c, w * 1.4, true)


func _draw_gear(o: Vector2, s: float, c: Color, w: float) -> void:
	var ctr := o + Vector2(s * 0.5, s * 0.5)
	draw_arc(ctr, s * 0.22, 0.0, TAU, 16, c, w, true)
	for i: int in 6:
		var a := float(i) * TAU / 6.0
		var d := Vector2(cos(a), sin(a))
		draw_line(ctr + d * s * 0.26, ctr + d * s * 0.40, c, w, true)


func _draw_sun(o: Vector2, s: float, c: Color, w: float) -> void:
	var ctr := o + Vector2(s * 0.5, s * 0.5)
	draw_circle(ctr, s * 0.20, c)
	for i: int in 8:
		var a := float(i) * TAU / 8.0
		var d := Vector2(cos(a), sin(a))
		draw_line(ctr + d * s * 0.28, ctr + d * s * 0.42, c, w, true)


func _draw_cube(o: Vector2, s: float, c: Color, w: float) -> void:
	var top := o + Vector2(s * 0.50, s * 0.12)
	var ml := o + Vector2(s * 0.16, s * 0.32)
	var mr := o + Vector2(s * 0.84, s * 0.32)
	var mid := o + Vector2(s * 0.50, s * 0.52)
	var bl := o + Vector2(s * 0.16, s * 0.70)
	var br := o + Vector2(s * 0.84, s * 0.70)
	var bot := o + Vector2(s * 0.50, s * 0.88)
	draw_polyline(PackedVector2Array([top, mr, br, bot, bl, ml, top]), c, w, true)
	draw_line(ml, mid, c, w, true)
	draw_line(mr, mid, c, w, true)
	draw_line(mid, bot, c, w, true)


func _draw_rotate(o: Vector2, s: float, c: Color, w: float) -> void:
	var ctr := o + Vector2(s * 0.5, s * 0.5)
	draw_arc(ctr, s * 0.32, 0.4, TAU - 0.5, 18, c, w, true)
	draw_line(o + Vector2(s * 0.72, s * 0.24), o + Vector2(s * 0.86, s * 0.36), c, w, true)
	draw_line(o + Vector2(s * 0.86, s * 0.36), o + Vector2(s * 0.70, s * 0.42), c, w, true)


func _draw_move(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_line(o + Vector2(s * 0.50, s * 0.14), o + Vector2(s * 0.50, s * 0.86), c, w, true)
	draw_line(o + Vector2(s * 0.14, s * 0.50), o + Vector2(s * 0.86, s * 0.50), c, w, true)
	draw_line(o + Vector2(s * 0.38, s * 0.26), o + Vector2(s * 0.50, s * 0.14), c, w, true)
	draw_line(o + Vector2(s * 0.62, s * 0.26), o + Vector2(s * 0.50, s * 0.14), c, w, true)
	draw_line(o + Vector2(s * 0.38, s * 0.74), o + Vector2(s * 0.50, s * 0.86), c, w, true)
	draw_line(o + Vector2(s * 0.62, s * 0.74), o + Vector2(s * 0.50, s * 0.86), c, w, true)


func _draw_zoom(o: Vector2, s: float, c: Color, w: float, mode: int) -> void:
	var ctr := o + Vector2(s * 0.42, s * 0.42)
	draw_arc(ctr, s * 0.26, 0.0, TAU, 18, c, w, true)
	draw_line(ctr + Vector2(s * 0.19, s * 0.19), o + Vector2(s * 0.86, s * 0.86), c, w * 1.2, true)
	if mode != 0:
		draw_line(ctr + Vector2(-s * 0.12, 0.0), ctr + Vector2(s * 0.12, 0.0), c, w, true)
	if mode > 0:
		draw_line(ctr + Vector2(0.0, -s * 0.12), ctr + Vector2(0.0, s * 0.12), c, w, true)


func _draw_sofa(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_rect(Rect2(o + Vector2(s * 0.16, s * 0.30), Vector2(s * 0.68, s * 0.30)), c, false, w)
	draw_rect(Rect2(o + Vector2(s * 0.10, s * 0.46), Vector2(s * 0.80, s * 0.28)), c, false, w)
	draw_line(o + Vector2(s * 0.20, s * 0.74), o + Vector2(s * 0.20, s * 0.84), c, w, true)
	draw_line(o + Vector2(s * 0.80, s * 0.74), o + Vector2(s * 0.80, s * 0.84), c, w, true)


func _draw_picture(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_rect(Rect2(o + Vector2(s * 0.14, s * 0.20), Vector2(s * 0.72, s * 0.60)), c, false, w)
	draw_circle(o + Vector2(s * 0.34, s * 0.38), s * 0.07, c)
	draw_polyline(
		PackedVector2Array(
			[
				o + Vector2(s * 0.20, s * 0.72),
				o + Vector2(s * 0.48, s * 0.48),
				o + Vector2(s * 0.80, s * 0.72)
			]
		),
		c,
		w,
		true
	)


func _draw_leaf(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_line(o + Vector2(s * 0.22, s * 0.82), o + Vector2(s * 0.76, s * 0.22), c, w, true)
	draw_arc(o + Vector2(s * 0.50, s * 0.48), s * 0.30, -PI * 0.75, PI * 0.25, 14, c, w, true)
	draw_arc(o + Vector2(s * 0.48, s * 0.54), s * 0.28, PI * 0.25, PI * 1.25, 14, c, w, true)


func _draw_bulb(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_arc(o + Vector2(s * 0.50, s * 0.40), s * 0.24, 0.0, TAU, 16, c, w, true)
	draw_line(o + Vector2(s * 0.38, s * 0.70), o + Vector2(s * 0.62, s * 0.70), c, w, true)
	draw_line(o + Vector2(s * 0.42, s * 0.82), o + Vector2(s * 0.58, s * 0.82), c, w, true)


func _draw_door(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_rect(Rect2(o + Vector2(s * 0.24, s * 0.14), Vector2(s * 0.52, s * 0.74)), c, false, w)
	draw_circle(o + Vector2(s * 0.64, s * 0.54), s * 0.05, c)


func _draw_wall(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_rect(Rect2(o + Vector2(s * 0.14, s * 0.20), Vector2(s * 0.72, s * 0.60)), c, false, w)
	draw_line(o + Vector2(s * 0.14, s * 0.40), o + Vector2(s * 0.86, s * 0.40), c, w * 0.8, true)
	draw_line(o + Vector2(s * 0.14, s * 0.60), o + Vector2(s * 0.86, s * 0.60), c, w * 0.8, true)
	draw_line(o + Vector2(s * 0.50, s * 0.20), o + Vector2(s * 0.50, s * 0.40), c, w * 0.8, true)
	draw_line(o + Vector2(s * 0.36, s * 0.40), o + Vector2(s * 0.36, s * 0.60), c, w * 0.8, true)


func _draw_half_wall(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_rect(Rect2(o + Vector2(s * 0.14, s * 0.48), Vector2(s * 0.72, s * 0.34)), c, false, w)
	draw_line(o + Vector2(s * 0.14, s * 0.65), o + Vector2(s * 0.86, s * 0.65), c, w * 0.8, true)
	draw_line(o + Vector2(s * 0.50, s * 0.48), o + Vector2(s * 0.50, s * 0.82), c, w * 0.8, true)


func _draw_floor(o: Vector2, s: float, c: Color, w: float) -> void:
	var pts := PackedVector2Array(
		[
			o + Vector2(s * 0.50, s * 0.16),
			o + Vector2(s * 0.86, s * 0.50),
			o + Vector2(s * 0.50, s * 0.84),
			o + Vector2(s * 0.14, s * 0.50),
			o + Vector2(s * 0.50, s * 0.16),
		]
	)
	draw_polyline(pts, c, w, true)
	draw_line(o + Vector2(s * 0.32, s * 0.33), o + Vector2(s * 0.68, s * 0.67), c, w * 0.8, true)
	draw_line(o + Vector2(s * 0.68, s * 0.33), o + Vector2(s * 0.32, s * 0.67), c, w * 0.8, true)


func _draw_sparkle(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_line(o + Vector2(s * 0.50, s * 0.12), o + Vector2(s * 0.50, s * 0.88), c, w, true)
	draw_line(o + Vector2(s * 0.12, s * 0.50), o + Vector2(s * 0.88, s * 0.50), c, w, true)
	draw_line(o + Vector2(s * 0.26, s * 0.26), o + Vector2(s * 0.74, s * 0.74), c, w * 0.8, true)
	draw_line(o + Vector2(s * 0.74, s * 0.26), o + Vector2(s * 0.26, s * 0.74), c, w * 0.8, true)


func _draw_road(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_line(o + Vector2(s * 0.30, s * 0.16), o + Vector2(s * 0.16, s * 0.84), c, w, true)
	draw_line(o + Vector2(s * 0.70, s * 0.16), o + Vector2(s * 0.84, s * 0.84), c, w, true)
	draw_line(o + Vector2(s * 0.50, s * 0.24), o + Vector2(s * 0.50, s * 0.42), c, w, true)
	draw_line(o + Vector2(s * 0.50, s * 0.56), o + Vector2(s * 0.50, s * 0.76), c, w, true)


func _draw_terrain(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_polyline(
		PackedVector2Array(
			[
				o + Vector2(s * 0.12, s * 0.78),
				o + Vector2(s * 0.40, s * 0.30),
				o + Vector2(s * 0.58, s * 0.58),
				o + Vector2(s * 0.72, s * 0.42),
				o + Vector2(s * 0.88, s * 0.78),
			]
		),
		c,
		w,
		true
	)


func _draw_flag(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_line(o + Vector2(s * 0.28, s * 0.16), o + Vector2(s * 0.28, s * 0.86), c, w, true)
	draw_colored_polygon(
		PackedVector2Array(
			[
				o + Vector2(s * 0.28, s * 0.18),
				o + Vector2(s * 0.80, s * 0.34),
				o + Vector2(s * 0.28, s * 0.52)
			]
		),
		c
	)


func _draw_cursor(o: Vector2, s: float, c: Color) -> void:
	draw_colored_polygon(
		PackedVector2Array(
			[
				o + Vector2(s * 0.26, s * 0.14),
				o + Vector2(s * 0.26, s * 0.80),
				o + Vector2(s * 0.46, s * 0.62),
				o + Vector2(s * 0.62, s * 0.86),
				o + Vector2(s * 0.72, s * 0.80),
				o + Vector2(s * 0.56, s * 0.56),
				o + Vector2(s * 0.78, s * 0.54),
			]
		),
		c
	)


func _draw_trash(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_line(o + Vector2(s * 0.18, s * 0.26), o + Vector2(s * 0.82, s * 0.26), c, w, true)
	draw_line(o + Vector2(s * 0.38, s * 0.16), o + Vector2(s * 0.62, s * 0.16), c, w, true)
	draw_rect(Rect2(o + Vector2(s * 0.26, s * 0.28), Vector2(s * 0.48, s * 0.56)), c, false, w)
	draw_line(o + Vector2(s * 0.42, s * 0.40), o + Vector2(s * 0.42, s * 0.72), c, w * 0.8, true)
	draw_line(o + Vector2(s * 0.58, s * 0.40), o + Vector2(s * 0.58, s * 0.72), c, w * 0.8, true)


func _draw_layers(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_polyline(
		PackedVector2Array(
			[
				o + Vector2(s * 0.50, s * 0.16),
				o + Vector2(s * 0.84, s * 0.36),
				o + Vector2(s * 0.50, s * 0.56),
				o + Vector2(s * 0.16, s * 0.36),
				o + Vector2(s * 0.50, s * 0.16),
			]
		),
		c,
		w,
		true
	)
	draw_polyline(
		PackedVector2Array(
			[
				o + Vector2(s * 0.18, s * 0.56),
				o + Vector2(s * 0.50, s * 0.74),
				o + Vector2(s * 0.82, s * 0.56)
			]
		),
		c,
		w,
		true
	)
	draw_polyline(
		PackedVector2Array(
			[
				o + Vector2(s * 0.18, s * 0.72),
				o + Vector2(s * 0.50, s * 0.88),
				o + Vector2(s * 0.82, s * 0.72)
			]
		),
		c,
		w,
		true
	)


func _draw_grid_all(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_rect(Rect2(o + Vector2(s * 0.16, s * 0.16), Vector2(s * 0.28, s * 0.28)), c, false, w)
	draw_rect(Rect2(o + Vector2(s * 0.56, s * 0.16), Vector2(s * 0.28, s * 0.28)), c, false, w)
	draw_rect(Rect2(o + Vector2(s * 0.16, s * 0.56), Vector2(s * 0.28, s * 0.28)), c, false, w)
	draw_rect(Rect2(o + Vector2(s * 0.56, s * 0.56), Vector2(s * 0.28, s * 0.28)), c, false, w)


func _draw_heart(o: Vector2, s: float, c: Color, w: float, filled: bool) -> void:
	var pts := PackedVector2Array(
		[
			o + Vector2(s * 0.50, s * 0.82),
			o + Vector2(s * 0.16, s * 0.46),
			o + Vector2(s * 0.18, s * 0.26),
			o + Vector2(s * 0.36, s * 0.20),
			o + Vector2(s * 0.50, s * 0.34),
			o + Vector2(s * 0.64, s * 0.20),
			o + Vector2(s * 0.82, s * 0.26),
			o + Vector2(s * 0.84, s * 0.46),
			o + Vector2(s * 0.50, s * 0.82),
		]
	)
	if filled:
		draw_colored_polygon(pts, c)
	else:
		draw_polyline(pts, c, w, true)


func _draw_undo(o: Vector2, s: float, c: Color, w: float, mirror: bool) -> void:
	var sx := -1.0 if mirror else 1.0
	var cx := o.x + s * 0.5
	var p0 := Vector2(cx - sx * s * 0.28, o.y + s * 0.36)
	var p1 := Vector2(cx + sx * s * 0.14, o.y + s * 0.36)
	var p2 := Vector2(cx + sx * s * 0.28, o.y + s * 0.56)
	var p3 := Vector2(cx + sx * s * 0.12, o.y + s * 0.74)
	draw_polyline(PackedVector2Array([p0, p1, p2, p3]), c, w, true)
	draw_line(p0, p0 + Vector2(sx * s * 0.16, -s * 0.14), c, w, true)
	draw_line(p0, p0 + Vector2(sx * s * 0.16, s * 0.14), c, w, true)


func _draw_save(o: Vector2, s: float, c: Color, w: float) -> void:
	draw_rect(Rect2(o + Vector2(s * 0.18, s * 0.16), Vector2(s * 0.64, s * 0.68)), c, false, w)
	draw_rect(
		Rect2(o + Vector2(s * 0.32, s * 0.16), Vector2(s * 0.36, s * 0.24)), c, false, w * 0.8
	)
	draw_rect(
		Rect2(o + Vector2(s * 0.30, s * 0.54), Vector2(s * 0.40, s * 0.30)), c, false, w * 0.8
	)
