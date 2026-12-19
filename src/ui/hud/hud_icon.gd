class_name HudIcon
extends NeonVectorIcon
## [NeonVectorIcon] plus the icons only the HUD needs: avatar, location pin, menu, alert.

const OWN := [&"user", &"pin", &"menu", &"alert", &"plus", &"minus", &"bag", &"orders"]


func _draw() -> void:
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
