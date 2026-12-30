extends SpeedoFace
## Pixel: digits and bars from blocks, like the city.

## Digits 3 wide and 5 high, row by row.
const GLYPHS: Array[String] = [
	"111101101101111",
	"010110010010111",
	"111001111100111",
	"111001111001111",
	"101101111001001",
	"111100111001111",
	"111100111101111",
	"111001010010010",
	"111101111101111",
	"111101111001111",
]
const BLOCKS := 20


func box(battery: bool) -> Vector2:
	return Vector2(124, 72 if battery else 52)


func _draw() -> void:
	_number(Vector2(8, 4), str(kmh).lpad(3), 6.0, NeonPalette.MOON)
	write(Vector2(82, 34), "km/h", 9, NeonPalette.NEON_PINK, HORIZONTAL_ALIGNMENT_LEFT)
	var lit := roundi(share * BLOCKS)
	for i: int in BLOCKS:
		var color := NeonPalette.NEON_PINK if i < lit else Color(NeonPalette.UI_TEXT_DIM, 0.3)
		draw_rect(Rect2(8.0 + i * 5.0, 40, 4, 8), color)
	if not has_battery():
		return
	var frame := NeonPalette.UI_TEXT_DIM
	for part: Rect2 in [
		Rect2(8, 56, 22, 2),
		Rect2(8, 66, 22, 2),
		Rect2(8, 58, 2, 8),
		Rect2(28, 58, 2, 8),
		Rect2(30, 60, 2, 4),
	]:
		draw_rect(part, frame)
	for i: int in ceili(percent / 25.0):
		draw_rect(Rect2(11.0 + i * 4.0, 59, 3, 6), battery_color())
	_number(Vector2(37, 57), str(percent), 2.0, text_color())
	var after := 37.0 + str(percent).length() * 8.0
	write(Vector2(after, 67), "%", 10, text_color(), HORIZONTAL_ALIGNMENT_LEFT)
	write(Vector2(118, 67), range_text, 9, text_color(), HORIZONTAL_ALIGNMENT_RIGHT)


func _number(at: Vector2, text: String, cell: float, color: Color) -> void:
	for i: int in text.length():
		if text[i] == " ":
			continue
		var glyph := GLYPHS[text[i].to_int()]
		for k: int in glyph.length():
			if glyph[k] == "1":
				var spot := Vector2(k % 3, k / 3) * cell + Vector2(i * cell * 4.0, 0)
				draw_rect(Rect2(at + spot, Vector2.ONE * (cell - 0.6)), color)
