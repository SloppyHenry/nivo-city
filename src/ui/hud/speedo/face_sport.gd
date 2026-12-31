extends "res://src/ui/hud/speedo/face_dial.gd"
## Sporty: large needle, scale and a red zone at the top.

const MID := Vector2(60, 56)
const RED_FROM := 160.0


func box(battery: bool) -> Vector2:
	return Vector2(120, 118 if battery else 100)


func _draw() -> void:
	draw_circle(MID, 53.0, Color(NeonPalette.NIGHT_SKY, 0.85), true, -1.0, true)
	draw_arc(MID, 52.0, FROM, FROM + SPAN, 64, NeonPalette.NEON_VIOLET, 1.5, true)
	draw_arc(MID, 49.5, angle(RED_FROM), angle(SCALE_KMH), 24, NeonPalette.SIGNAL_RED, 4.0, true)
	scale_marks(MID, NeonPalette.UI_TEXT, NeonPalette.UI_TEXT)
	needle(MID, NeonPalette.NEON_ORANGE, 3.0)
	draw_circle(MID, 4.0, NeonPalette.UI_TEXT, true, -1.0, true)
	write(Vector2(MID.x, 76), "km/h", 7, NeonPalette.UI_TEXT_DIM)
	write(Vector2(MID.x, 93), str(kmh), 15, NeonPalette.UI_TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
	battery_row(115, 8, 112)
