class_name IconButton
extends Button
## Narrow button with a line icon instead of text; the explanation is in the tooltip.
## Color: muted normally, accent on mouse/focus, neon pink when selected, dark when disabled.

const SIDE := 15.0

var glyph_id: StringName = &""
var stroke_width: float = 1.0

var _glyph: Control


func _init(id: StringName = &"", tip: String = "", side: float = SIDE) -> void:
	glyph_id = id
	tooltip_text = tip
	stroke_width = 1.5 if side >= 20.0 else 1.0
	custom_minimum_size = Vector2(side, side)
	focus_mode = Control.FOCUS_NONE
	_glyph = Control.new()
	_glyph.name = "Glyph"
	_glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glyph.draw.connect(_draw_glyph)
	add_child(_glyph)
	toggled.connect(func(_on: bool) -> void: _glyph.queue_redraw())
	for s: Signal in [mouse_entered, mouse_exited, button_down, button_up, resized]:
		s.connect(_glyph.queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED or what == NOTIFICATION_ENABLED:
		if _glyph != null:
			_glyph.queue_redraw()


func _color() -> Color:
	if disabled:
		return Color(NeonPalette.UI_TEXT_DIM, 0.4)
	if button_pressed:
		return NeonPalette.UI_FOCUS
	if is_hovered():
		return NeonPalette.UI_ACCENT
	return NeonPalette.UI_TEXT


func _draw_glyph() -> void:
	var scale := minf(size.x, size.y) * 0.6 / IconGlyphs.GRID
	var origin := (size - Vector2.ONE * IconGlyphs.GRID * scale) * 0.5
	var color := _color()
	for line: PackedVector2Array in IconGlyphs.lines(glyph_id):
		var pts := PackedVector2Array()
		for p: Vector2 in line:
			pts.append(origin + p * scale)
		_glyph.draw_polyline(pts, color, stroke_width, true)
