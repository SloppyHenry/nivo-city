extends SpeedoFace
## Plain: the number and the battery, no ornament.


func box(battery: bool) -> Vector2:
	return Vector2(90, 50 if battery else 34)


func _draw() -> void:
	var ink := NeonPalette.UI_TEXT
	write(Vector2(56, 30), str(kmh), 30, ink, HORIZONTAL_ALIGNMENT_RIGHT, true)
	write(Vector2(61, 30), "km/h", 9, NeonPalette.UI_TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT)
	if has_battery():
		write(
			Vector2(5, 47),
			"%d %%" % percent,
			10,
			text_color(Color(ink, pulse)),
			HORIZONTAL_ALIGNMENT_LEFT
		)
		write(Vector2(85, 47), range_text, 9, text_color(), HORIZONTAL_ALIGNMENT_RIGHT)
