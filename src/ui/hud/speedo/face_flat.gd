extends SpeedoFace
## Style C: flat and slim, a row of blocks instead of an arc.

const BLOCKS := 22


func box(battery: bool) -> Vector2:
	return Vector2(130, 58 if battery else 44)


func _draw() -> void:
	var ink := NeonPalette.UI_TEXT
	write(Vector2(60, 30), str(kmh), 30, ink, HORIZONTAL_ALIGNMENT_RIGHT, true)
	write(Vector2(65, 30), "km/h", 9, NeonPalette.UI_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	var lit := roundi(share * BLOCKS)
	for i: int in BLOCKS:
		var color := NeonPalette.NEON_CYAN if i < lit else Color(NeonPalette.UI_TEXT_DIM, 0.35)
		draw_rect(Rect2(5.0 + i * 5.5, 36, 4, 6), color)
	battery_row(55, 5, 125)
