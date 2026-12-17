class_name NeonHudStyle
extends RefCounted
## Shared style helpers matching the Blender neonpixel-hud.py voxel-neon design.

const TOOL_COLORS: Dictionary = {
	&"select": NeonPalette.NEON_CYAN,
	&"start": NeonPalette.NEON_ORANGE,
	&"street": NeonPalette.UI_TEXT,
	&"district": NeonPalette.NEON_GREEN,
	&"house": NeonPalette.NEON_CYAN,
	&"green": NeonPalette.NEON_GREEN,
	&"terrain": NeonPalette.NEON_YELLOW,
	&"water": NeonPalette.NEON_CYAN,
	&"demolish": NeonPalette.NEON_PINK,
}


static func panel(fill: Color, border: Color, pad: float = 3.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(1)
	sb.set_content_margin_all(pad)
	return sb


static func flat_box(fill: Color, pad: float = 2.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_content_margin_all(pad)
	return sb


static func active_magenta() -> Color:
	return NeonPalette.FOG.lerp(NeonPalette.NEON_PINK, 0.25)


static func cta_magenta() -> Color:
	return NeonPalette.FOG.lerp(NeonPalette.NEON_PINK, 0.35)


## Dual-color 1px neon top accent strip (e.g. Pink left, Cyan right).
static func dual_top_bar(left_col: Color, right_col: Color) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 0)
	bar.custom_minimum_size.y = 2.0
	for col: Color in [left_col, right_col]:
		var r := ColorRect.new()
		r.color = col
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.custom_minimum_size.y = 2.0
		bar.add_child(r)
	return bar


## Single 1px neon divider line.
static func hline(col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.custom_minimum_size.y = 1.0
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r


## Square icon button with PixelIcon inside and customizable normal/active border.
static func pixel_btn(
	id: StringName,
	icon_col: Color,
	tip: String,
	side: float,
	fill: Color,
	border: Color,
	active_border: Color = NeonPalette.NEON_GREEN
) -> Button:
	var b := Button.new()
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(side, side)
	b.add_theme_stylebox_override("normal", panel(fill, border, 1.0))
	b.add_theme_stylebox_override("hover", panel(NeonPalette.SIDEWALK, icon_col, 1.0))
	b.add_theme_stylebox_override("pressed", panel(active_magenta(), active_border, 1.0))
	b.add_theme_stylebox_override("hover_pressed", panel(active_magenta(), active_border, 1.0))
	var icon := PixelIcon.new(id, icon_col, side - 4.0)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(icon)
	return b
