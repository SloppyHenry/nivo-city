class_name HudParts
extends RefCounted
## Small building blocks shared by the HUD styles: labels, thin bars, frames.

const SIZE := UiFonts.SIZE
const SIZE_SMALL := 8


## A label in IBM Plex Sans like the menus (its digits are all equally wide).
## [param outline] gives a dark edge for frameless styles.
static func label(color: Color, size := SIZE, outline := false, medium := false) -> Label:
	var out := Label.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font := UiFonts.sans_medium() if medium else UiFonts.sans()
	if font != null:
		out.add_theme_font_override("font", font)
	out.add_theme_font_size_override("font_size", size)
	out.add_theme_color_override("font_color", color)
	if outline:
		out.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
		out.add_theme_constant_override("outline_size", 4)
	return out


## A thin glowing Nivo-Glass pill bar from 0 to 1 in [param color].
static func bar(color: Color, height := 4.0) -> ProgressBar:
	var out := ProgressBar.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.max_value = 1.0
	out.step = 0.0
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	NeonMenuStyle.style_progress_bar(out, height, color)
	return out


## A glass panel like those of the menus; only the padding in SCHLICHT. [param radius] and
## [param pad] in UI pixels.
static func glass(
	look: HudLook, radius := NeonMenuStyle.RADIUS, pad := Vector2(5, 3)
) -> PanelContainer:
	var out := PanelContainer.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_glass(out, look, radius, pad)
	return out


## Puts the glass of [param look] behind [param panel]; safe to call again on a style change.
static func set_glass(
	panel: PanelContainer, look: HudLook, radius := NeonMenuStyle.RADIUS, pad := Vector2(5, 3)
) -> void:
	panel.add_theme_stylebox_override("panel", NeonGlassStyle.empty_box(pad.x, pad.y))
	var bg := panel.get_node_or_null("NeonMenuBg") as NeonMenuBg
	if bg == null:
		bg = NeonMenuBg.new(look.kind, radius)
		panel.add_child(bg)
	bg.kind = look.kind
	bg.visible = look.framed


## A square menu button with [param id] as its symbol, for the mouse.
static func icon_button(id: StringName, color: Color, side: float, icon_side: float) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	NeonMenuStyle.style_button(b)
	b.custom_minimum_size = Vector2(side, side)
	var symbol := HudParts.icon(id, color, icon_side)
	symbol.name = "Icon"
	symbol.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	b.add_child(symbol)
	return b


## A vector icon ([UiIcon]) of [param side] pixels.
static func icon(id: StringName, color: Color, side := 10.0) -> UiIcon:
	var out := UiIcon.new(id, color, side)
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
