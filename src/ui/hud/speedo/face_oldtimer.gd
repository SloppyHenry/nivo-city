extends "res://src/ui/hud/speedo/face_dial.gd"
## Vintage: cream dial in a chrome ring, fine needle, warm light.

const MID := Vector2(56, 57)
const GLOW_STEPS := 24


func box(battery: bool) -> Vector2:
	return Vector2(112, 128 if battery else 113)


func _draw() -> void:
	draw_circle(MID, 55.0, NeonPalette.UI_TEXT_DIM, true, -1.0, true)
	draw_circle(MID, 53.5, NeonPalette.MOON, true, -1.0, true)
	draw_circle(MID, 51.0, NeonPalette.WINDOW_CREAM, true, -1.0, true)
	# Warm light from the middle: many faint discs add up to a soft fall-off.
	for i: int in GLOW_STEPS:
		var radius := 50.0 * (1.0 - float(i) / GLOW_STEPS)
		draw_circle(MID, radius, Color(NeonPalette.LAMP_WARM, 0.035), true, -1.0, true)
	var ink := NeonPalette.NIGHT_SKY
	scale_marks(MID, ink, ink)
	needle(MID, NeonPalette.SIGNAL_RED, 1.4)
	draw_circle(MID, 3.5, ink, true, -1.0, true)
	write(Vector2(MID.x, 76), "km/h", 7, ink)
	draw_rect(Rect2(MID.x - 15, 82, 30, 14), ink)
	write(Vector2(MID.x, 93), str(kmh), 11, NeonPalette.WINDOW_CREAM)
	battery_row(125, 6, 106)
