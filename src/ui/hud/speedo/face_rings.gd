extends SpeedoFace
## Style B: two arcs, the speed outside and the battery inside.

const MID := Vector2(56, 52)
const FROM := PI * 0.75
const SPAN := PI * 1.5


func box(battery: bool) -> Vector2:
	return Vector2(112, 102 if battery else 92)


func _draw() -> void:
	var track := Color(NeonPalette.UI_TEXT_DIM, 0.35)
	draw_arc(MID, 46.0, FROM, FROM + SPAN, 48, track, 5.0, true)
	glow_arc(MID, 46.0, FROM, FROM + SPAN * share, NeonPalette.NEON_CYAN, 5.0)
	if has_battery():
		draw_arc(MID, 37.0, FROM, FROM + SPAN, 48, track, 2.0, true)
		glow_arc(MID, 37.0, FROM, FROM + SPAN * percent / 100.0, battery_color(), 2.5)
	write(Vector2(MID.x, 57), str(kmh), 24, NeonPalette.UI_TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
	write(Vector2(MID.x, 69), "km/h", 8, NeonPalette.UI_TEXT_DIM)
	if has_battery():
		battery_icon(Rect2(34, 90, 15, 8))
		write(Vector2(55, 98), "%d %%" % percent, 10, text_color(), HORIZONTAL_ALIGNMENT_LEFT)
