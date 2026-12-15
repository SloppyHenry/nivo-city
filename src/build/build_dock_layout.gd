class_name BuildDockLayout
extends RefCounted
## Frame of the map editor HUD in the violet glass look of the main menu:
## top bar, tool panel with map card on the left, properties panel on the
## right, catalog below and a status bar. Only builds nodes; [BuildDock] fills them.

## Areas in the 640×360 reference image (x from the left or right edge).
const MARGIN := 6.0
const TOP_H := 22.0
const SIDE_TOP := 32.0
const LEFT_W := 90.0
const RIGHT_W := 116.0
const MAP_H := 58.0
const CATALOG_H := 70.0
const STATUS_H := 22.0
## Map card below the tool panel; the minimap sits inside it.
const MAP_RECT := Rect2(MARGIN, 196.0, LEFT_W, MAP_H)


static func panel(root: Control, glow: bool = true) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := NeonMenuStyle.panel(5.0)
	if not glow:
		sb.shadow_size = 3
	p.add_theme_stylebox_override("panel", sb)
	root.add_child(p)
	NeonMenuStyle.glass_panel(p)
	return p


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
	parent.add_child(ic)
	return ic


## Panel header: icon, title and optionally a "×"; returns the × button or null.
static func header(parent: Node, id: StringName, title: String, closable: bool) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	parent.add_child(row)
	icon(row, id, 10.0, NeonPalette.MOON)
	var l := label(row, title, NeonMenuStyle.SIZE_ENTRY, NeonPalette.MOON, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var x: Button = null
	if closable:
		x = flat_icon(&"close", "Schließen", Vector2(12.0, 12.0))
		row.add_child(x)
	parent.add_child(NeonMenuStyle.divider())
	return x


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
	b.add_child(ic)
	return b


## Pill with icon and text (top bar, catalog tabs, CTA).
static func pill(id: StringName, text: String, active: bool, cb: Callable) -> Button:
	var b := NeonMenuStyle.icon_button(id, text, active)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 15.0
	b.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## Square icon button (view buttons in the status bar).
static func square(id: StringName, tip: String, lit: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(19.0, 15.0)
	NeonMenuStyle.style_button(b, lit)
	var ic := NeonMenuIcon.new(id, NeonPalette.MOON, 9.0, 1.1)
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(ic)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## Tool tile: icon on top, name below; lit when active.
static func tool_tile(id: StringName, text: String, active: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = text
	b.custom_minimum_size = Vector2(38.0, 25.0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	NeonMenuStyle.style_button(b, active)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var ic := icon(col, id, 11.0, NeonPalette.MOON)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var l := label(col, text, NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT, active)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	b.pressed.connect(cb)
	return b


## Catalog card: picture and name; lit when chosen.
static func item_card(title: String, tex: Texture2D, active: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = title
	b.custom_minimum_size = Vector2(56.0, 44.0)
	NeonMenuStyle.style_button(b, active)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var pic := TextureRect.new()
	pic.texture = tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(pic)
	var l := label(col, title, NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT, active)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	b.pressed.connect(cb)
	return b


## Small value pill like "60 FPS" or "Bearbeitungsmodus".
static func badge(parent: Node, text: String, col: Color, dot: bool = false) -> Label:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", NeonMenuStyle.stepper_box(false))
	parent.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	p.add_child(row)
	if dot:
		var d := ColorRect.new()
		d.color = NeonPalette.NEON_PINK
		d.custom_minimum_size = Vector2(5.0, 5.0)
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(d)
	return label(row, text, NeonMenuStyle.SIZE_ROW, col, true)


## Thin vertical separator for bars.
static func vline(parent: Node) -> void:
	var line := ColorRect.new()
	line.color = Color(NeonPalette.SCHEME_VIOLET_COOL, 0.3)
	line.custom_minimum_size = Vector2(1.0, 12.0)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)


static func spacer(parent: Node) -> void:
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(gap)
