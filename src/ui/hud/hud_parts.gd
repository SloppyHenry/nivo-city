class_name HudParts
extends RefCounted
## Small building blocks shared by the HUD styles: labels, thin bars, frames.

const SIZE := UiFonts.SIZE
const SIZE_SMALL := 8


## A label; mono for numbers, [param sans] for words like the menus (IBM Plex Sans).
## [param outline] gives a dark edge for frameless styles.
static func label(
	color: Color, size := SIZE, outline := false, medium := false, sans := false
) -> Label:
	var out := Label.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font: Font
	if sans:
		font = UiFonts.sans_medium() if medium else UiFonts.sans()
	else:
		font = UiFonts.mono_medium() if medium else UiFonts.mono()
	if font != null:
		out.add_theme_font_override("font", font)
	out.add_theme_font_size_override("font_size", size)
	out.add_theme_color_override("font_color", color)
	if outline:
		out.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
		out.add_theme_constant_override("outline_size", 4)
	return out


## A thin bar from 0 to 1 in [param color] on a dark track.
static func bar(color: Color, height := 3.0) -> ProgressBar:
	var out := ProgressBar.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.show_percentage = false
	out.max_value = 1.0
	out.step = 0.0
	out.custom_minimum_size = Vector2(0.0, height)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = Color(NeonPalette.AMBIENT, 0.6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	out.add_theme_stylebox_override("background", track)
	out.add_theme_stylebox_override("fill", fill)
	return out


## A dark panel with a 1 px edge in [param edge] and a cut top-left corner like a neon sign.
static func frame(look: HudLook, edge: Color) -> PanelContainer:
	var out := PanelContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(NeonPalette.SIGN_PANEL, look.panel_alpha)
	box.border_color = edge
	box.set_border_width_all(1)
	box.corner_radius_top_left = 4
	box.corner_detail = 1
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 3
	box.content_margin_bottom = 4
	if look.glow > 0:
		box.shadow_color = Color(edge, 0.35)
		box.shadow_size = look.glow
	out.add_theme_stylebox_override("panel", box)
	return out


## A rounded glass panel (the look of the reference HUD): dark violet fill, 1 px edge in
## [param edge], a soft glow in NEON; nothing visible in SCHLICHT (only the padding). [param radius] and [param pad] in UI pixels.
static func glass(look: HudLook, edge: Color, radius := 5, pad := Vector2(5, 3)) -> PanelContainer:
	var out := PanelContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_stylebox_override("panel", glass_box(look, edge, radius, pad))
	HudSheen.attach(out, edge, radius, look.glow > 0)
	return out


## The style box of [method glass].
static func glass_box(
	look: HudLook, edge: Color, radius := 5, pad := Vector2(5, 3)
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.FOG, 0.22), look.panel_alpha)
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	box.anti_aliasing_size = 0.6
	box.content_margin_left = pad.x
	box.content_margin_right = pad.x
	box.content_margin_top = pad.y
	box.content_margin_bottom = pad.y
	if not look.framed:
		box.bg_color = Color(0, 0, 0, 0)
		box.set_border_width_all(0)
	elif look.glow > 0:
		box.shadow_color = Color(edge, 0.35)
		box.shadow_size = look.glow
	return box


## A vector icon ([HudIcon]) of [param side] pixels.
static func icon(id: StringName, color: Color, side := 10.0) -> NeonVectorIcon:
	var out := HudIcon.new(id, color, side, 1.2)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return out


## A small filled square, used as a colour marker.
static func dot(color: Color, side := 3.0) -> ColorRect:
	var out := ColorRect.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.color = color
	out.custom_minimum_size = Vector2(side, side)
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return out


## Places [param node] at a screen corner: [param preset] is a Control layout preset.
static func pin(node: Control, preset: Control.LayoutPreset, offset: Vector2) -> void:
	node.set_anchors_preset(preset)
	var right := preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT]
	node.grow_horizontal = Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END
	if preset == Control.PRESET_CENTER_TOP:
		node.grow_horizontal = Control.GROW_DIRECTION_BOTH
	node.offset_left = -offset.x if right else offset.x
	node.offset_right = node.offset_left
	node.offset_top = offset.y
	node.offset_bottom = offset.y
