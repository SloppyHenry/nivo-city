class_name WorkshopWidgets
extends RefCounted
## Building blocks of the workshop screen in the game's glass look ([NeonGlassStyle]),
## sized for the 640 × 360 UI grid.

const TEXT := NeonPalette.UI_TEXT
const DIM := NeonPalette.UI_TEXT_DIM
static var accent: Color = NeonMenuStyle.rim
const MONEY := NeonPalette.NEON_YELLOW
const GOOD := NeonPalette.NEON_GREEN
const BAD := NeonPalette.NEON_ORANGE
const MARK := NeonPalette.NEON_PINK
const SLOT_SIZE := Vector2(74, 34)


## A glass panel at [param rect] under [param parent].
static func panel(parent: Control, rect: Rect2) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", NeonMenuStyle.panel(6.0))
	p.position = rect.position
	p.size = rect.size
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(p)
	NeonMenuStyle.glass_panel(p, NeonMenuBg.Kind.PANEL, NeonMenuStyle.RADIUS_WINDOW)
	return p


static func label(parent: Node, text: String, sz: int, col: Color, medium := false) -> Label:
	return NeonGlassStyle.lbl(parent, text, sz, col, medium)


## One carousel slot: icon or text, highlighted in the middle, a pink dot for open changes.
static func slot(content: Dictionary, middle: bool, far: bool, changed: bool) -> Control:
	var box := PanelContainer.new()
	box.custom_minimum_size = SLOT_SIZE
	var edge := Color(accent, 0.9) if middle else Color(0, 0, 0, 0)
	var style := NeonGlassStyle.glass(edge, NeonMenuStyle.RADIUS, 2, 2, 0.35 if middle else 0.0)
	if middle:
		style.border_width_bottom = 2
		style.shadow_color = Color(accent, 0.35)
		style.shadow_size = 4
	box.add_theme_stylebox_override("panel", style)
	box.modulate.a = 1.0 if middle else (0.22 if far else 0.5)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 1)
	box.add_child(col)
	if content.has("icon"):
		var icon := UiIcon.new(StringName(content["icon"]), TEXT, 16.0)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(icon)
	var cap := label(col, str(content.get("text", "")), 6 if content.has("icon") else 8, TEXT)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if changed:
		box.draw.connect(func() -> void: box.draw_rect(Rect2(box.size.x - 7, 4, 3, 3), MARK))
	return box


## One choice of the left list: optional colour swatch, name, price or "eingebaut".
static func row(choice: Dictionary, price: int, owned: bool, chosen: bool) -> Control:
	var box := PanelContainer.new()
	var edge := Color(accent, 0.9) if chosen else Color(0, 0, 0, 0)
	box.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(edge, NeonMenuStyle.RADIUS, 5, 3, 0.3 if chosen else 0.0)
	)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 5)
	box.add_child(line)
	if choice.has("farbe"):
		var sw := ColorRect.new()
		sw.color = Color(str(choice["farbe"]))
		sw.custom_minimum_size = Vector2(12, 8)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(sw)
	var name := label(line, str(choice["name"]), 7, TEXT if chosen else DIM, true)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tag := "eingebaut" if owned else (money(price) if price > 0 else UiFormat.free_label())
	label(line, tag, 6, GOOD if owned else MONEY)
	return box


## A value bar of the stats panel: [param old] and [param now] as factors (1 = factory).
static func stat(parent: Control, title: String, old: float, now: float) -> void:
	var head := HBoxContainer.new()
	parent.add_child(head)
	var t := label(head, title, 6, DIM)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var d := now / maxf(old, 0.001) - 1.0
	if absf(d) > 0.005:
		label(
			head,
			("+" if d > 0.0 else "−") + str(roundi(absf(d) * 100.0)) + " %",
			6,
			GOOD if d > 0.0 else BAD
		)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(0, 4)
	parent.add_child(bar)
	bar.draw.connect(
		func() -> void:
			var w := bar.size.x
			var f := func(v: float) -> float: return clampf(v / 2.5, 0.0, 1.0) * w
			_bar(bar, w, NeonPalette.FOG)
			if absf(d) > 0.005:
				_bar(bar, f.call(maxf(old, now)), GOOD if d > 0.0 else BAD)
			_bar(bar, f.call(minf(old, now)), NeonMenuStyle.accent)
	)


static func _bar(item: Control, width: float, color: Color) -> void:
	var box := NeonMenuStyle.box(color, color, 2, 0.0, 0.0, 0.0)
	item.draw_style_box(box, Rect2(0.0, 0.0, width, 4.0))


## A pill button in unified Nivo-Glass look.
static func button(parent: Control, text: String, strong: bool, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	NeonMenuStyle.style_button(b, strong)
	b.add_theme_font_size_override("font_size", 7)
	b.pressed.connect(pressed)
	parent.add_child(b)
	return b


static func money(n: int) -> String:
	return UiFormat.money(n)
