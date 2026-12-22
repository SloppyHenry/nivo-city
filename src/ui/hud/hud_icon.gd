class_name HudIcon
extends NeonVectorIcon
## [NeonVectorIcon] plus the icons only the HUD needs: avatar, location pin, menu, alert.

const OWN := [&"user", &"pin", &"menu", &"alert", &"plus", &"minus", &"bag", &"orders"]
## Sky and battery symbols, drawn by [method _draw_sky].
const SKY := [&"moon", &"cloud", &"rain", &"snow", &"battery"]


func _draw() -> void:
	if icon_id in SKY:
		_draw_sky()
		return
	if not icon_id in OWN:
		super()
		return
	var s := minf(size.x, size.y)
	if s <= 1.0:
		return
	var o := (size - Vector2(s, s)) * 0.5
	var c := tint
	var w := stroke
	var dark := NeonPalette.NIGHT_SKY
	match icon_id:
		&"plus", &"minus":
			var mid := o + Vector2(s, s) * 0.5
			draw_line(mid - Vector2(s * 0.4, 0), mid + Vector2(s * 0.4, 0), c, w * 1.3)
			if icon_id == &"plus":
				draw_line(mid - Vector2(0, s * 0.4), mid + Vector2(0, s * 0.4), c, w * 1.3)
		&"user":
			draw_circle(o + Vector2(s * 0.5, s * 0.34), s * 0.20, c)
			draw_arc(o + Vector2(s * 0.5, s * 0.98), s * 0.38, PI, TAU, 16, c, s * 0.16, true)
		&"pin":
			var top := o + Vector2(s * 0.5, s * 0.36)
			draw_circle(top, s * 0.30, c)
			var tip := PackedVector2Array(
				[
					top + Vector2(-s * 0.26, s * 0.15),
					top + Vector2(s * 0.26, s * 0.15),
					o + Vector2(s * 0.5, s * 0.96)
				]
			)
			draw_colored_polygon(tip, c)
			draw_circle(top, s * 0.11, dark)
		&"menu":
			for y: float in [0.24, 0.5, 0.76]:
				draw_line(
					o + Vector2(s * 0.14, s * y), o + Vector2(s * 0.86, s * y), c, w * 1.4, true
				)
		&"alert":
			draw_circle(o + Vector2(s * 0.5, s * 0.5), s * 0.48, c)
			draw_line(
				o + Vector2(s * 0.5, s * 0.2),
				o + Vector2(s * 0.5, s * 0.6),
				dark,
				maxf(w, s * 0.15),
				true
			)
			draw_circle(o + Vector2(s * 0.5, s * 0.78), s * 0.08, dark)
		&"bag":
			draw_rect(
				Rect2(o + Vector2(s * 0.18, s * 0.34), Vector2(s * 0.64, s * 0.54)),
				c,
				false,
				w,
				true
			)
			draw_arc(o + Vector2(s * 0.5, s * 0.34), s * 0.18, PI, TAU, 12, c, w, true)
			draw_line(o + Vector2(s * 0.36, s * 0.54), o + Vector2(s * 0.64, s * 0.54), c, w, true)
		&"orders":
			draw_rect(
				Rect2(o + Vector2(s * 0.2, s * 0.14), Vector2(s * 0.6, s * 0.72)), c, false, w, true
			)
			for y: float in [0.36, 0.54, 0.72]:
				var rx := 0.68 if y < 0.7 else 0.54
				draw_line(o + Vector2(s * 0.32, s * y), o + Vector2(s * rx, s * y), c, w, true)


func _draw_sky() -> void:
	var s := minf(size.x, size.y)
	if s <= 1.0:
		return
	var o := (size - Vector2(s, s)) * 0.5
	match icon_id:
		&"moon":
			_draw_moon(o, s)
		&"battery":
			_draw_battery(o, s)
		_:
			_draw_cloud(o, s, 0.0 if icon_id == &"cloud" else -0.12)
			var y0 := o.y + s * 0.74
			for i: int in 3:
				var x := o.x + s * (0.32 + 0.18 * i)
				if icon_id == &"rain":
					draw_line(
						Vector2(x, y0), Vector2(x - s * 0.06, y0 + s * 0.16), tint, stroke, true
					)
				elif icon_id == &"snow":
					draw_circle(Vector2(x, y0 + s * 0.08), s * 0.05, tint)


## Filled cloud, [param dy] shifts it up (fraction of [param s]) to make room for drops.
func _draw_cloud(o: Vector2, s: float, dy: float) -> void:
	var up := Vector2(0.0, s * dy)
	draw_circle(o + up + Vector2(s * 0.32, s * 0.56), s * 0.17, tint)
	draw_circle(o + up + Vector2(s * 0.54, s * 0.44), s * 0.23, tint)
	draw_circle(o + up + Vector2(s * 0.75, s * 0.58), s * 0.15, tint)
	draw_rect(Rect2(o + up + Vector2(s * 0.32, s * 0.56), Vector2(s * 0.43, s * 0.17)), tint)


## Crescent: a big circle minus a smaller one pushed up and to the right.
func _draw_moon(o: Vector2, s: float) -> void:
	var outer := 0.36 * s
	var inner := 0.30 * s
	var dist := 0.22 * s
	var along := (dist * dist + outer * outer - inner * inner) / (2.0 * dist)
	var half := sqrt(outer * outer - along * along)
	var alpha := acos(along / outer)
	var gamma := atan2(half, along - dist)
	var dir := -PI / 4.0
	var c0 := o + Vector2(s * 0.44, s * 0.56)
	var c1 := c0 + Vector2.from_angle(dir) * dist
	var pts := PackedVector2Array()
	for i: int in 13:
		var a := dir + alpha + (TAU - 2.0 * alpha) * i / 12.0
		pts.append(c0 + Vector2.from_angle(a) * outer)
	for i: int in 13:
		var a := dir + TAU - gamma - (TAU - 2.0 * gamma) * i / 12.0
		pts.append(c1 + Vector2.from_angle(a) * inner)
	draw_colored_polygon(pts, tint)


func _draw_battery(o: Vector2, s: float) -> void:
	draw_rect(
		Rect2(o + Vector2(s * 0.08, s * 0.28), Vector2(s * 0.74, s * 0.44)),
		tint,
		false,
		stroke,
		true
	)
	draw_rect(Rect2(o + Vector2(s * 0.84, s * 0.42), Vector2(s * 0.08, s * 0.16)), tint)
	draw_rect(Rect2(o + Vector2(s * 0.16, s * 0.36), Vector2(s * 0.40, s * 0.28)), tint)
