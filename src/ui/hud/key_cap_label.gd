class_name KeyCapLabel
extends Label
## The text of a [KeyCap], drawn so that its capitals sit exactly in the middle of the cap's
## face. A plain label centres the font's line box (room for descenders included) and snaps to
## whole UI pixels, which leaves letters visibly low and to one side.

## Cap height of IBM Plex Mono as a share of the font size.
const CAP_HEIGHT := 0.698
## Thickness of the cap's upper and lower rim ([method KeyCap.cap_box]).
const RIM_TOP := 1.0
const RIM_BOTTOM := 2.0

var ink: Color = NeonPalette.MOON:
	set(value):
		ink = value
		queue_redraw()


func _init(font_size: int = 7) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mono := UiFonts.mono_medium()
	if mono != null:
		add_theme_font_override("font", mono)
	add_theme_font_size_override("font_size", font_size)
	# The label only measures the text; [method _draw] paints it.
	add_theme_color_override("font_color", Color(ink, 0.0))


## Baseline of capitals of [param font_size] centred on the face of a cap [param height] high.
static func baseline(height: float, font_size: int) -> float:
	return (RIM_TOP + height - RIM_BOTTOM + CAP_HEIGHT * font_size) * 0.5


func _draw() -> void:
	var cap := get_parent() as Control
	if cap == null or text.is_empty():
		return
	var font := get_theme_font("font")
	var font_size := get_theme_font_size("font_size")
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	var at := Vector2((cap.size.x - width) * 0.5, baseline(cap.size.y, font_size)) - position
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, ink)
