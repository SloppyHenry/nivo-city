class_name LicenseRow
extends Button
## One line of the credits list: the work on the left, its license on the right. It draws the
## license itself, so long lists (radio, Rust packages) stay at one node per line.

## Accept on the row: on to the buttons of the detail card.
signal opened

const HEIGHT := 14.0
const LICENSE_WIDTH := 78.0

var entry: Dictionary = {}


func _init(data: Dictionary) -> void:
	entry = data
	text = str(data["werk"])
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	clip_text = true
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	custom_minimum_size.y = HEIGHT
	focus_mode = Control.FOCUS_ALL
	add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	_box("normal", Color(NeonMenuColors.deep, 0.0), Color(NeonMenuColors.violet, 0.0))
	_box("hover", Color(NeonMenuColors.violet, 0.14), Color(NeonMenuColors.violet, 0.4))
	_box("pressed", Color(NeonMenuStyle.accent, 0.3), NeonMenuStyle.rim)
	_box("focus", Color(NeonMenuStyle.accent, 0.3), NeonMenuStyle.rim)


func _box(state: String, bg: Color, edge: Color) -> void:
	var box := NeonMenuStyle.box(bg, edge, NeonMenuStyle.RADIUS_SMALL, 0.0, 5.0, 1.0)
	box.content_margin_right = LICENSE_WIDTH + 8.0
	add_theme_stylebox_override(state, box)


func _draw() -> void:
	var font := UiFonts.sans()
	if font == null:
		return
	var px := NeonMenuStyle.SIZE_SMALL
	var base := (size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5
	var line := TextLine.new()
	line.add_string(str(entry["lizenz"]), font, px)
	line.width = LICENSE_WIDTH
	line.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var at := Vector2(size.x - LICENSE_WIDTH - 5.0, base - line.get_line_ascent())
	line.draw(get_canvas_item(), at, NeonMenuStyle.heading_color)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		accept_event()
		opened.emit()
