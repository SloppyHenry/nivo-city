class_name NeonSwitch
extends RefCounted
## Draws a [CheckButton] as a rounded neon switch: violet track with a light knob
## on the right when on, dark track with the knob on the left when off.


## Removes text, icons and boxes of [param b] and draws the switch instead.
static func dress(b: CheckButton) -> void:
	var blank := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	for key: String in [
		"checked",
		"unchecked",
		"checked_disabled",
		"unchecked_disabled",
		"checked_mirrored",
		"unchecked_mirrored"
	]:
		b.add_theme_icon_override(key, blank)
	var empty := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(state, empty)
	b.draw.connect(_draw.bind(b))
	b.focus_entered.connect(b.queue_redraw)
	b.focus_exited.connect(b.queue_redraw)
	b.mouse_entered.connect(b.queue_redraw)
	b.mouse_exited.connect(b.queue_redraw)
	b.toggled.connect(func(_on: bool) -> void: b.queue_redraw())


static func _draw(b: CheckButton) -> void:
	var h := minf(b.size.y, 11.0)
	var w := h * 2.0
	var rect := Rect2(Vector2(b.size.x - w, (b.size.y - h) * 0.5), Vector2(w, h))
	var on := b.button_pressed
	var lit := b.has_focus() or b.is_hovered()
	var track := NeonMenuStyle.box(
		Color(NeonMenuStyle.accent, 0.95) if on else Color(NeonPalette.NIGHT_SKY, 0.9),
		NeonMenuStyle.rim if (on or lit) else Color(NeonPalette.SCHEME_VIOLET_COOL, 0.4),
		int(h * 0.5),
		4.0 if on else 0.0,
		0.0,
		0.0
	)
	if b.disabled:
		track.bg_color = Color(track.bg_color, 0.4)
	b.draw_style_box(track, rect)
	var r := h * 0.5 - 2.0
	var cx := rect.end.x - h * 0.5 if on else rect.position.x + h * 0.5
	b.draw_circle(
		Vector2(cx, rect.get_center().y),
		r,
		NeonPalette.MOON if on else NeonPalette.UI_TEXT_DIM,
		true,
		-1.0,
		true
	)
