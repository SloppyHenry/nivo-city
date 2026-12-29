class_name ShopUi
extends RefCounted
## Quiet widgets of the shop window and the house bar: fields without a rim, and one lit look
## for the chosen element. Only builds widgets.

## Height of a row, width of its name and of its field.
const H := 14.0
const KEYS := 46.0
const FIELD := 132.0
const TILE := 30.0
const ENTRY_H := 17.0
const RADIUS := 4
const DOT := 9.0


static func flat(strength := 0.10, radius := RADIUS) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(NeonPalette.MOON, strength)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	return sb


static func lit(radius := RADIUS) -> StyleBoxFlat:
	var sb := flat(1.0, radius)
	sb.bg_color = NeonMenuStyle.accent.darkened(0.2)
	sb.shadow_color = Color(NeonMenuStyle.accent, 0.35)
	sb.shadow_size = 2
	return sb


## Button that is lit when chosen and quiet otherwise.
static func button(text: String, on: bool, cb: Callable, quiet: StyleBox = null) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = H
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_SMALL)
	b.set_meta(&"quiet", quiet if quiet != null else flat(0.06))
	light(b, on)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func light(b: Button, on: bool) -> void:
	var quiet: StyleBox = b.get_meta(&"quiet")
	var hover := flat(0.16)
	for margin: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		hover.set_content_margin(margin, quiet.get_margin(margin))
	b.add_theme_stylebox_override("normal", lit() if on else quiet)
	b.add_theme_stylebox_override("hover", lit() if on else hover)
	b.add_theme_stylebox_override("pressed", lit())
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("disabled", quiet)
	b.add_theme_color_override("font_color", NeonPalette.MOON if on else NeonPalette.UI_TEXT)


## Gives a button of the glass look ([NeonMenuStyle]) the quiet one.
static func flatten(b: Button, on: bool, quiet: StyleBox = null) -> void:
	var glass := b.get_node_or_null("NeonMenuBg") as CanvasItem
	if glass != null:
		glass.visible = false
	b.set_meta(&"quiet", quiet if quiet != null else flat(0.06))
	light(b, on)


## Buttons side by side on one field, one of them lit; [param cb] gets the index.
static func segments(names: Array[String], on: int, wide: float, cb: Callable) -> PanelContainer:
	var back := PanelContainer.new()
	var sb := flat()
	sb.content_margin_left = 0.0
	sb.content_margin_right = 0.0
	back.add_theme_stylebox_override("panel", sb)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := HBoxContainer.new()
	row.name = "Wahl"
	row.add_theme_constant_override("separation", 0)
	back.add_child(row)
	for i: int in names.size():
		var b := button(names[i], i == on, cb.bind(i), StyleBoxEmpty.new())
		b.custom_minimum_size.x = wide
		row.add_child(b)
	return back


## Lights segment [param on] of [method segments].
static func choose_segment(back: PanelContainer, on: int) -> void:
	var buttons := back.get_child(0).get_children()
	for i: int in buttons.size():
		light(buttons[i] as Button, i == on)


## Row with its name on the left.
static func line(col: Control, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.custom_minimum_size.y = H
	col.add_child(row)
	var l := text(row, key, NeonPalette.UI_TEXT_DIM)
	l.custom_minimum_size.x = KEYS
	return row


## Row that sums up a page and opens it; [param pic] may be null.
static func entry(col: Control, title: String, pic: Control, words: String, cb: Callable) -> Button:
	var b := button("", false, cb)
	b.custom_minimum_size = Vector2(FIELD, ENTRY_H)
	line(col, title).add_child(b)
	var inner := HBoxContainer.new()
	inner.add_theme_constant_override("separation", 5)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(inner)
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 6.0
	inner.offset_right = -6.0
	if pic != null:
		inner.add_child(pic)
	var l := text(inner, words, NeonPalette.MOON)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	BuildDockLayout.icon(inner, &"chevron_r", 7.0, NeonPalette.UI_TEXT_DIM)
	return b


static func text(parent: Control, words: String, color: Color) -> Label:
	var l := BuildDockLayout.label(parent, words, NeonMenuStyle.SIZE_SMALL, color)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


## Words to press, without a field.
static func link(parent: Control, words: String, cb: Callable) -> Button:
	var b := button(words, false, cb, StyleBoxEmpty.new())
	parent.add_child(b)
	return b


static func divider(col: Control) -> void:
	var rule := ColorRect.new()
	rule.color = Color(NeonPalette.MOON, 0.12)
	rule.custom_minimum_size.y = 1.0
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 3)
	pad.add_theme_constant_override("margin_bottom", 3)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(rule)
	col.add_child(pad)


static func knob(on: bool, cb: Callable) -> CheckButton:
	var b := CheckButton.new()
	b.focus_mode = Control.FOCUS_NONE
	b.button_pressed = on
	b.custom_minimum_size = Vector2(22.0, H)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	NeonSwitch.dress(b)
	b.toggled.connect(cb)
	return b


## The six neon colors as dots, [param on] with a rim; [param cb] gets the index.
static func dots(parent: Control, on: int, cb: Callable) -> void:
	for i: int in NeonPalette.NEON_COLORS.size():
		var b := Button.new()
		b.name = "Farbe%d" % i
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(16.0, H)
		for state: String in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		var dot := Panel.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.position = Vector2(0.0, (H - DOT) * 0.5)
		dot.size = Vector2(DOT, DOT)
		var sb := flat(1.0, 5)
		sb.bg_color = NeonPalette.NEON_COLORS[i]
		if i == on:
			sb.border_color = NeonPalette.MOON
			sb.set_border_width_all(1)
			sb.set_expand_margin_all(1.5)
		dot.add_theme_stylebox_override("panel", sb)
		b.add_child(dot)
		b.pressed.connect(cb.bind(i))
		parent.add_child(b)
