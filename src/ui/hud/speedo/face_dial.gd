extends SpeedoFace
## A round dial with a needle from 0 to [constant SpeedoFace.SCALE_KMH]: the base of the
## sports and the vintage style. Ticks, numbers and needle each keep their own radius; the
## lower quarter the needle never enters holds the unit and the number.

const FROM := PI * 0.75
const SPAN := PI * 1.5
const TICKS := 20
const NEEDLE := 29.0


func angle(speed: float) -> float:
	return FROM + SPAN * clampf(speed / SCALE_KMH, 0.0, 1.0)


func scale_marks(mid: Vector2, ink: Color, numbers: Color) -> void:
	for i: int in TICKS + 1:
		var dir := Vector2.from_angle(FROM + SPAN * i / TICKS)
		var long := i % 4 == 0
		draw_line(
			mid + dir * (44.0 if long else 46.0), mid + dir * 49.0, ink, 1.6 if long else 0.8, true
		)
		if long:
			var at := mid + dir * 36.0
			write(at + Vector2(0, 2.5), str(int(SCALE_KMH) * i / TICKS), 7, numbers)


func needle(mid: Vector2, color: Color, width: float) -> void:
	var dir := Vector2.from_angle(angle(float(kmh)))
	draw_line(mid - dir * 7.0, mid + dir * NEEDLE, color, width, true)
