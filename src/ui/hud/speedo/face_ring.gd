extends SpeedoFace
## Style A: a neon arc around the number, the battery in its own line below.

const MID := Vector2(54, 46)
const RADIUS := 40.0
const FROM := PI * 0.833
const SPAN := PI * 1.334


func box(battery: bool) -> Vector2:
	return Vector2(108, 98 if battery else 74)


func _draw() -> void:
	draw_arc(MID, RADIUS, FROM, FROM + SPAN, 48, Color(NeonPalette.UI_TEXT_DIM, 0.35), 4.0, true)
	glow_arc(MID, RADIUS, FROM, FROM + SPAN * share, NeonPalette.NEON_CYAN, 4.0)
	write(Vector2(MID.x, 52), str(kmh), 26, NeonPalette.UI_TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
	write(Vector2(MID.x, 64), "km/h", 8, NeonPalette.UI_TEXT_DIM)
	if has_battery():
		draw_line(Vector2(6, 79), Vector2(102, 79), Color(NeonPalette.UI_TEXT_DIM, 0.35), 1.0)
		battery_row(93, 4, 104)
