class_name BuildDockLayout
extends RefCounted
## Measures and widgets of the map editor HUD in the violet glass look of the main
## menu. Only builds widgets; [BuildDockFrame] places the areas, [BuildDock] fills them.

## Areas in the 640×360 reference image (x from the left or right edge).
const MARGIN := 4.0
const GAP := 3.0
const TOP_H := 18.0
const SIDE_TOP := MARGIN + TOP_H + GAP
const RAIL_W := 22.0
const RAIL_BTN := 16.0
const PROPS_W := 112.0
const STATUS_H := 19.0
## Distance of the context bar and the overview map from the bottom edge.
const BOTTOM := MARGIN + STATUS_H + GAP
const MINI_SIZE := Vector2(76.0, 50.0)
## Card in the context bar.
const CARD := Vector2(40.0, 36.0)


static func panel(root: Control, glow: bool = true) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := NeonMenuStyle.panel(4.0)
	if not glow:
		sb.shadow_size = 3
	p.add_theme_stylebox_override("panel", sb)
	root.add_child(p)
	NeonMenuStyle.glass_panel(p)
	return p


## Slim bar: less padding above and below (top bar, status line).
static func slim(p: PanelContainer, pad: float) -> void:
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad


static func label(parent: Node, text: String, size: int, col: Color, medium := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	var f := UiFonts.sans_medium() if medium else UiFonts.sans()
	if f != null:
		l.add_theme_font_override("font", f)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


static func icon(
	parent: Node, id: StringName, side: float, col: Color = NeonPalette.MOON
) -> NeonMenuIcon:
	var ic := NeonMenuIcon.new(id, col, side, 1.1)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(ic)
	return ic


## Icon button without a box (only the glyph).
static func flat_icon(id: StringName, tip: String, side: Vector2) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.custom_minimum_size = side
	var clear := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, clear)
	var ic := NeonMenuIcon.new(id, NeonPalette.UI_TEXT, minf(side.x, side.y) - 3.0, 1.1)
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	return b


## Pill with icon and text (top bar, CTA).
static func pill(id: StringName, text: String, active: bool, cb: Callable) -> Button:
	var b := NeonMenuStyle.icon_button(id, text, active)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 13.0
	b.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## Square icon button (rail, undo/redo, overview map).
static func square(id: StringName, tip: String, lit: bool, cb: Callable, side := 13.0) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(side, side)
	NeonMenuStyle.style_button(b, lit)
	var ic := NeonMenuIcon.new(id, NeonPalette.MOON, side * 0.6, 1.1)
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## Text chip of a filter row; lit when chosen.
static func chip(text: String, active: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 12.0
	NeonMenuStyle.style_button(b, active)
	b.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_SMALL)
	b.pressed.connect(cb)
	return b


## Small caps label in front of a group of chips ("ART").
static func caption(parent: Node, text: String) -> void:
	var l := label(parent, text.to_upper(), 5, NeonPalette.UI_TEXT_DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## Catalog card: picture and name; lit when chosen.
static func item_card(title: String, tex: Texture2D, active: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = title
	b.custom_minimum_size = CARD
	NeonMenuStyle.style_button(b, active)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var pic := TextureRect.new()
	pic.texture = tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(pic)
	var l := label(col, title, 5, NeonPalette.UI_TEXT, active)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.pressed.connect(cb)
	return b


## Thin vertical separator for bars.
static func vline(parent: Node) -> void:
	var line := ColorRect.new()
	line.color = Color(NeonPalette.SCHEME_VIOLET_COOL, 0.3)
	line.custom_minimum_size = Vector2(1.0, 10.0)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)


## Thin horizontal separator (rail groups).
static func hline(parent: Node) -> void:
	var line := ColorRect.new()
	line.color = Color(NeonPalette.SCHEME_VIOLET_COOL, 0.35)
	line.custom_minimum_size = Vector2(10.0, 1.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)


static func spacer(parent: Node) -> void:
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(gap)
