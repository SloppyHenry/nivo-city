class_name NeonMenuStyle
extends RefCounted
## Violet glass look of all menus: rounded dark panels with a soft neon glow,
## menu entries that light up violet when selected, pill tabs, steppers and
## switches. Colors only from [NeonPalette].

## Font sizes in pixels of the 640×360 reference image.
const SIZE_ENTRY := 8
const SIZE_ROW := 7
const SIZE_TITLE := 10
const SIZE_HEADING := 8
const SIZE_SMALL := 6
## The three corner radii of the whole interface: windows, bars and HUD boxes; buttons, cards,
## fields and slots; key caps, swatches and chips inside of them. Bars and switches are pills.
const RADIUS_WINDOW := 10
const RADIUS := 7
const RADIUS_SMALL := 4

## Accent of the selection (violet that leans a little to pink).
static var accent: Color = NeonPalette.NEON_VIOLET.lerp(NeonPalette.NEON_PINK, 0.18)
## Light rim of selected surfaces.
static var rim: Color = NeonPalette.NEON_VIOLET.lerp(NeonPalette.MOON, 0.45)
## Color of section headings.
static var heading_color: Color = NeonPalette.SCHEME_VIOLET_COOL.lerp(NeonPalette.NEON_CYAN, 0.4)


## Rounded box; [param glow] > 0 adds a neon halo in [param edge].
static func box(
	bg: Color,
	edge: Color,
	radius: int = RADIUS,
	glow: float = 0.0,
	pad_x: float = 6.0,
	pad_y: float = 3.0,
	border: int = 1
) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = edge
	b.set_border_width_all(border)
	b.set_corner_radius_all(radius)
	b.anti_aliasing = true
	b.anti_aliasing_size = 0.6
	b.content_margin_left = pad_x
	b.content_margin_right = pad_x
	b.content_margin_top = pad_y
	b.content_margin_bottom = pad_y
	if glow > 0.0:
		b.shadow_color = Color(edge, 0.55)
		b.shadow_size = int(glow)
	return b


## Large dialog panel: dark violet glass with a glowing violet rim. The flat boxes below take
## the colors of the shader glass ([NeonMenuColors]), so both kinds look alike side by side.
static func panel(pad: float = 8.0) -> StyleBoxFlat:
	var b := box(
		Color(NeonMenuColors.deep, 0.97),
		Color(NeonMenuColors.violet, 0.9),
		RADIUS_WINDOW,
		7.0,
		pad,
		pad
	)
	b.shadow_color = Color(NeonMenuColors.violet, 0.3)
	return b


## Inner card (info box, player card): slightly lighter glass, thin rim.
static func card(pad: float = 5.0) -> StyleBoxFlat:
	return box(
		Color(NeonMenuColors.deep.lightened(0.04), 0.75),
		Color(NeonMenuColors.violet, 0.45),
		RADIUS,
		0.0,
		pad,
		pad
	)


## Menu entry / button states: idle glass, hover lighter, selected violet with glow.
static func entry_idle() -> StyleBoxFlat:
	return box(Color(NeonMenuColors.deep, 0.94), Color(NeonMenuColors.violet, 0.55))


static func entry_hover() -> StyleBoxFlat:
	return box(
		Color(NeonMenuColors.deep.lerp(NeonMenuColors.violet, 0.18), 0.94),
		Color(NeonMenuColors.violet, 0.9)
	)


static func entry_active() -> StyleBoxFlat:
	var b := box(Color(accent.darkened(0.25), 0.95), rim, RADIUS, 6.0)
	b.shadow_color = Color(accent, 0.6)
	return b


static func entry_disabled() -> StyleBoxFlat:
	return box(Color(NeonMenuColors.deep, 0.5), Color(NeonMenuColors.violet, 0.25))


## Input field: like an idle entry, the rim lights up while typing.
static func field(focused: bool, pad_x := 6.0, pad_y := 3.0) -> StyleBoxFlat:
	var edge := rim if focused else Color(NeonMenuColors.violet, 0.45)
	return box(
		Color(NeonMenuColors.deep, 0.95), edge, RADIUS, 3.0 if focused else 0.0, pad_x, pad_y
	)


## Value box of a stepper row ("‹ Hoch ›").
static func stepper_box(focused: bool) -> StyleBoxFlat:
	return field(focused, 14.0, 1.0)


## Applies all button states to [param b] (overrides, independent of the theme).
static func style_button(b: Button, primary: bool = false) -> void:
	var idle := entry_active() if primary else entry_idle()
	b.add_theme_stylebox_override("normal", idle)
	b.add_theme_stylebox_override("hover", entry_active() if primary else entry_hover())
	b.add_theme_stylebox_override("pressed", entry_active())
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), rim, RADIUS, 4.0, 6.0, 3.0, 2))
	b.add_theme_stylebox_override("disabled", entry_disabled())
	b.add_theme_color_override("font_color", NeonPalette.MOON)
	b.add_theme_color_override("font_hover_color", NeonPalette.MOON)
	b.add_theme_color_override("font_focus_color", NeonPalette.MOON)
	b.add_theme_color_override("font_pressed_color", NeonPalette.MOON)
	b.add_theme_font_size_override("font_size", SIZE_ENTRY)
	var medium := UiFonts.sans_medium()
	if medium != null:
		b.add_theme_font_override("font", medium)
	glassify(b, primary)


## Replaces the button's boxes by invisible ones (same spacing) and draws the
## violet-to-blue glass behind it instead; it follows hover, focus and disabled.
static func glassify(b: Button, primary: bool = false) -> void:
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var src := b.get_theme_stylebox(state)
		var sb := StyleBoxFlat.new()
		if src != null:
			for side: int in 4:
				sb.set_content_margin(side as Side, src.get_content_margin(side as Side))
		sb.bg_color = Color(0, 0, 0, 0)
		b.add_theme_stylebox_override(state, sb)
	b.set_meta(&"glass_primary", primary)
	var bg := b.get_node_or_null("NeonMenuBg") as NeonMenuBg
	if bg == null:
		bg = NeonMenuBg.new(NeonMenuBg.Kind.IDLE, RADIUS)
		b.add_child(bg)
		b.draw.connect(_refresh_glass.bind(b, bg))
	b.queue_redraw()


## Keeps a button lit (e.g. the menu entry whose overlay is open).
static func set_lit(b: Button, on: bool) -> void:
	b.set_meta(&"glass_lit", on)
	b.queue_redraw()


static func _refresh_glass(b: Button, bg: NeonMenuBg) -> void:
	var lit := bool(b.get_meta(&"glass_lit", false)) or bool(b.get_meta(&"glass_primary", false))
	var kind := NeonMenuBg.Kind.IDLE
	if lit or (b.focus_mode != Control.FOCUS_NONE and b.has_focus()) or b.button_pressed:
		kind = NeonMenuBg.Kind.ACTIVE
	elif b.disabled:
		kind = NeonMenuBg.Kind.DISABLED
	elif b.is_hovered():
		kind = NeonMenuBg.Kind.HOVER
	if bg.kind != kind:
		bg.kind = kind


## Styles a ProgressBar in the glowing violet Nivo-Glass pill look of [WorldLoadScreen].
static func style_progress_bar(
	bar: ProgressBar, height: float = 6.0, fill_color: Color = accent
) -> void:
	var r := maxi(2, ceili(height * 0.5))
	var edge := rim if fill_color == accent else fill_color.lerp(NeonPalette.MOON, 0.55)
	bar.show_percentage = false
	bar.custom_minimum_size.y = height
	bar.add_theme_stylebox_override("fill", box(fill_color, edge, r, 4.0, 0.0, 0.0))
	bar.add_theme_stylebox_override(
		"background",
		box(Color(NeonPalette.FOG, 0.85), Color(NeonPalette.NEON_VIOLET, 0.45), r, 0.0, 0.0, 0.0)
	)


## Glass panel behind [param c] (keeps the spacing of its current panel box).
static func glass_panel(
	c: Control, kind: NeonMenuBg.Kind = NeonMenuBg.Kind.PANEL, r: float = RADIUS_WINDOW
) -> void:
	var src := c.get_theme_stylebox("panel")
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	if src != null:
		for side: int in 4:
			sb.set_content_margin(side as Side, src.get_content_margin(side as Side))
	c.add_theme_stylebox_override("panel", sb)
	if c.get_node_or_null("NeonMenuBg") == null:
		c.add_child(NeonMenuBg.new(kind, r))


## Button with a vector icon on the left and text, e.g. "✓ Übernehmen".
static func icon_button(icon: StringName, text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	style_button(b, primary)
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := b.get_theme_stylebox(state) as StyleBoxFlat
		if sb != null:
			sb.content_margin_left = 20.0
			sb.content_margin_right = 9.0
	var ic := UiIcon.new(icon, NeonPalette.MOON, 9.0)
	ic.anchor_top = 0.5
	ic.anchor_bottom = 0.5
	ic.offset_left = 7.0
	ic.offset_right = 16.0
	ic.offset_top = -4.5
	ic.offset_bottom = 4.5
	b.add_child(ic)
	b.custom_minimum_size.y = 17.0
	return b


## The round "×" in the corner of every window.
static func close_button(tip := "Schließen (Esc)") -> Button:
	var b := HudParts.icon_button(&"close", NeonPalette.MOON, 16.0, 9.0)
	b.tooltip_text = tip
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


## Section heading: bluish violet text with a thin line below.
static func heading(text: String) -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", heading_color)
	l.add_theme_font_size_override("font_size", SIZE_HEADING)
	var medium := UiFonts.sans_medium()
	if medium != null:
		l.add_theme_font_override("font", medium)
	col.add_child(l)
	col.add_child(divider())
	return col


## Thin violet line.
static func divider() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(NeonMenuColors.violet, 0.3)
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line
