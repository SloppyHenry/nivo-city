class_name SpeedoFace
extends Control
## Base of the speed display styles: holds the values, a style only draws them. Every style
## keeps its parts in their own zones, so nothing covers anything else at any value.

## Below this battery share (%) it turns amber, below [constant EMPTY] it pulses.
const LOW := 20
const EMPTY := 10
## Top of the scale of the dial styles (km/h).
const SCALE_KMH := 200.0

var kmh := 0
## Speed as a share of the car's top speed, 0..1.
var share := 0.0
## Battery of the own car in percent, -1 in another car.
var percent := -1
## Range or "charging", already worded.
var range_text := ""
## Strength of the battery warning, 0..1.
var pulse := 1.0

var _shown := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = box(true)


## Size of the drawing, with or without a battery.
func box(_battery: bool) -> Vector2:
	return Vector2(100, 60)


func set_values(speed_kmh: int, of_top: float, battery: int, reach: String) -> void:
	kmh = speed_kmh
	share = clampf(of_top, 0.0, 1.0)
	percent = battery
	range_text = reach
	var key := "%d %.3f %d %s %.2f" % [kmh, share, percent, range_text, pulse]
	if key == _shown:
		return
	_shown = key
	custom_minimum_size = box(percent >= 0)
	queue_redraw()


func has_battery() -> bool:
	return percent >= 0


func is_low() -> bool:
	return has_battery() and percent < LOW


func battery_color() -> Color:
	var color := NeonPalette.TUNNEL_SHOW if is_low() else NeonPalette.NEON_GREEN
	return Color(color, pulse)


func text_color(normal := NeonPalette.UI_TEXT) -> Color:
	return NeonPalette.TUNNEL_SHOW if is_low() else normal


## Text on the baseline at [param at]; [param align] says which side [param at] is.
func write(
	at: Vector2,
	text: String,
	height: int,
	color: Color,
	align := HORIZONTAL_ALIGNMENT_CENTER,
	medium := false
) -> void:
	var font := UiFonts.sans_medium() if medium else UiFonts.sans()
	if font == null:
		font = get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, height).x
	var x := at.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= width * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= width
	draw_string(font, Vector2(x, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, height, color)


func glow_arc(
	mid: Vector2, radius: float, from: float, to: float, color: Color, width: float
) -> void:
	if to <= from:
		return
	draw_arc(mid, radius, from, to, 48, Color(color, 0.22 * color.a), width * 2.2, true)
	draw_arc(mid, radius, from, to, 48, color, width, true)


## A battery symbol filling [param rect], its nub to the right.
func battery_icon(rect: Rect2, frame := NeonPalette.UI_TEXT_DIM) -> void:
	draw_rect(rect, frame, false, 1.0)
	var nub := Vector2(2.0, rect.size.y * 0.4)
	draw_rect(Rect2(rect.end.x + 0.5, rect.position.y + rect.size.y * 0.3, nub.x, nub.y), frame)
	var inner := rect.grow(-2.0)
	inner.size.x *= clampf(percent / 100.0, 0.0, 1.0)
	draw_rect(inner, battery_color())


## Symbol, percent and range in one line with its baseline at [param y].
func battery_row(y: float, left: float, right: float, ink := NeonPalette.UI_TEXT) -> void:
	if not has_battery():
		return
	battery_icon(Rect2(left, y - 8.0, 15.0, 8.0))
	write(
		Vector2(left + 22.0, y), "%d %%" % percent, 10, text_color(ink), HORIZONTAL_ALIGNMENT_LEFT
	)
	write(Vector2(right, y), range_text, 9, text_color(ink), HORIZONTAL_ALIGNMENT_RIGHT)
