class_name NeonGlassStyle
extends RefCounted
## Shared Neon-Glassmorphism HUD style helpers (glass boxes, labels, nav and tool buttons)
## used by the build bars and the tuning workshop.
## Every color derives strictly from [NeonPalette].


static func glass(
	border: Color = Color(NeonPalette.NEON_CYAN, 0.44),
	radius: int = 7,
	pad_x: float = 6.0,
	pad_y: float = 4.0,
	fill_alpha: float = 0.86,
	_glow_alpha: float = 0.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.FOG, 0.24), fill_alpha)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


static func empty_box(pad_x: float = 4.0, pad_y: float = 2.0) -> StyleBoxEmpty:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


## Attaches an exact SDF rounded neon background + contour-hugging glow behind [param b].
static func attach_sdf(
	b: Button,
	active: bool,
	radius: float = 6.0,
	accent: Color = NeonPalette.NEON_VIOLET,
	pill_idle: bool = false,
	is_card: bool = false
) -> NeonSdfBg:
	var empty := empty_box(0.0, 0.0)
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", empty)
	b.add_theme_stylebox_override("pressed", empty)
	b.add_theme_stylebox_override("focus", empty)
	b.add_theme_stylebox_override("disabled", empty)
	var fl: Color
	var fr: Color
	var bd: Color
	var gl: Color
	var sheen := 0.06
	var bw := 1.0
	if active:
		if is_card:
			fl = Color(NeonPalette.FOG.lerp(accent, 0.34), 0.90)
			fr = Color(NeonPalette.NIGHT_SKY.lerp(accent, 0.28), 0.90)
			bd = accent.lerp(NeonPalette.NEON_PINK, 0.45)
			gl = Color(bd, 0.48)
			bw = 1.35
			sheen = 0.09
		else:
			var hi := (
				accent.lerp(NeonPalette.NEON_PINK, 0.40)
				if accent == NeonPalette.NEON_VIOLET
				else accent
			)
			fl = Color(NeonPalette.FOG.lerp(hi, 0.62), 0.94)
			fr = Color(NeonPalette.FOG.lerp(accent, 0.46), 0.94)
			bd = hi.lerp(NeonPalette.UI_TEXT, 0.28)
			gl = Color(hi, 0.46)
			bw = 1.15
			sheen = 0.11
	elif is_card:
		fl = Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.NEON_VIOLET, 0.10), 0.86)
		fr = Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.NEON_VIOLET, 0.05), 0.86)
		bd = Color(NeonPalette.NEON_VIOLET, 0.30)
		gl = Color(NeonPalette.NEON_CYAN, 0.0)
		sheen = 0.03
	elif pill_idle:
		fl = Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.FOG, 0.26), 0.80)
		fr = fl
		bd = Color(NeonPalette.NEON_VIOLET, 0.36)
		gl = Color(NeonPalette.NEON_VIOLET, 0.0)
		sheen = 0.03
	else:
		fl = Color(0.0, 0.0, 0.0, 0.0)
		fr = fl
		bd = Color(0.0, 0.0, 0.0, 0.0)
		gl = Color(0.0, 0.0, 0.0, 0.0)
		sheen = 0.0
	var bg := NeonSdfBg.new(fl, fr, bd, gl, radius, bw, 5.0 if active else 2.0, 2.3, sheen)
	b.add_child(bg)
	b.mouse_entered.connect(
		func() -> void:
			if not active:
				bg.set_colors(
					Color(NeonPalette.ASPHALT.lerp(NeonPalette.FOG, 0.45), 0.78),
					Color(NeonPalette.ASPHALT.lerp(NeonPalette.FOG, 0.30), 0.78),
					Color(NeonPalette.NEON_CYAN, 0.65),
					Color(NeonPalette.NEON_CYAN, 0.20),
					0.05
				)
	)
	b.mouse_exited.connect(
		func() -> void:
			if not active:
				bg.set_colors(fl, fr, bd, gl, sheen)
	)
	return bg


static func lbl(
	parent: Node, text: String, sz: int, col: Color, medium: bool = false, mono: bool = false
) -> Label:
	var l := Label.new()
	l.text = text
	var f: Font = (
		(UiFonts.mono_medium() if medium else UiFonts.mono())
		if mono
		else (UiFonts.sans_medium() if medium else UiFonts.sans())
	)
	if f != null:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


## Formats an integer with German thousand dots (`1.250.750`).
static func format_num(n: int) -> String:
	var neg := n < 0
	var s := str(absi(n))
	var out := ""
	var c := 0
	for i: int in range(s.length() - 1, -1, -1):
		if c > 0 and c % 3 == 0:
			out = "." + out
		out = s[i] + out
		c += 1
	return ("-" if neg else "") + out


static func nav_btn(
	icon: StringName, text: String, active: bool, cb: Callable, pill_bg: bool = false
) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	attach_sdf(b, active, 6.0, NeonPalette.NEON_VIOLET, pill_bg, false)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 3)
	b.add_child(h)
	var ic := NeonVectorIcon.new(
		icon, NeonPalette.UI_TEXT if active else NeonPalette.UI_TEXT_DIM, 8.0, 1.1
	)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var tl := lbl(h, text, 6, NeonPalette.UI_TEXT if active else NeonPalette.UI_TEXT_DIM, active)
	tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(float(text.length()) * 4.3 + 24.0, 17.0)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func icon_tool_btn(
	icon: StringName,
	tip: String,
	active: bool,
	col: Color,
	cb: Callable,
	side: Vector2 = Vector2(20.0, 18.0),
	accent: Color = NeonPalette.NEON_VIOLET,
	tile: bool = false
) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.custom_minimum_size = side
	attach_sdf(b, active, 5.0, accent, tile, false)
	var ic := NeonVectorIcon.new(icon, NeonPalette.UI_TEXT if active else col, 10.0, 1.2)
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(ic)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b
