extends SpeedoFace
## Retro digital: seven segment digits like a dashboard of the eighties.

## Lit segments per digit: top, upper left, upper right, middle, lower left, lower right, bottom.
const SEGMENTS: Array[String] = [
	"1110111",
	"0010010",
	"1011101",
	"1011011",
	"0111010",
	"1101011",
	"1101111",
	"1010010",
	"1111111",
	"1111011",
]
const DIGIT := Vector2(16, 30)
const CELLS := 10


func box(battery: bool) -> Vector2:
	return Vector2(116, 66 if battery else 40)


func _draw() -> void:
	var text := str(kmh).lpad(3)
	for i: int in 3:
		_digit(Vector2(8.0 + i * 21.0, 5.0), text[i])
	write(Vector2(75, 35), "km/h", 9, NeonPalette.NEON_CYAN, HORIZONTAL_ALIGNMENT_LEFT)
	if not has_battery():
		return
	var lit := ceili(percent / 10.0)
	for i: int in CELLS:
		var color := battery_color() if i < lit else Color(NeonPalette.UI_TEXT_DIM, 0.3)
		draw_rect(Rect2(8.0 + i * 10.0, 43, 8, 6), color)
	write(Vector2(8, 62), "%d %%" % percent, 10, text_color(), HORIZONTAL_ALIGNMENT_LEFT)
	write(Vector2(108, 62), range_text, 9, text_color(), HORIZONTAL_ALIGNMENT_RIGHT)


func _digit(at: Vector2, figure: String) -> void:
	var w := DIGIT.x
	var h := DIGIT.y * 0.5
	var bars: Array[Rect2] = [
		Rect2(2, 0, w - 4, 3),
		Rect2(0, 2, 3, h - 3),
		Rect2(w - 3, 2, 3, h - 3),
		Rect2(2, h - 1.5, w - 4, 3),
		Rect2(0, h + 1, 3, h - 3),
		Rect2(w - 3, h + 1, 3, h - 3),
		Rect2(2, DIGIT.y - 3, w - 4, 3),
	]
	var on := "0000000" if figure == " " else SEGMENTS[figure.to_int()]
	for i: int in bars.size():
		var color := NeonPalette.NEON_CYAN if on[i] == "1" else Color(NeonPalette.NEON_CYAN, 0.08)
		draw_rect(Rect2(at + bars[i].position, bars[i].size), color)
