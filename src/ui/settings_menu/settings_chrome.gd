class_name SettingsChrome
extends RefCounted
## Builds the frame parts of [SettingsMenu]: header with close button, pill tab
## row, preview picture with info box and the footer buttons.

## Icon per tab (same order as the TabContainer's children).
const TAB_ICONS: Array[StringName] = [&"monitor", &"video", &"speaker", &"keyboard", &"phone"]


## Gear, title and an "×" on the right; returns the close button.
static func header(parent: Control, title: String) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	parent.add_child(row)
	var gear := NeonMenuIcon.new(&"gear", NeonMenuStyle.heading_color, 13.0, 1.3)
	gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(gear)
	var l := Label.new()
	l.text = title
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_TITLE)
	l.add_theme_color_override("font_color", NeonPalette.MOON)
	var medium := UiFonts.sans_medium()
	if medium != null:
		l.add_theme_font_override("font", medium)
	row.add_child(l)
	var close := Button.new()
	close.custom_minimum_size = Vector2(15.0, 15.0)
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Schließen"
	var clear := StyleBoxEmpty.new()
	var hover := NeonMenuStyle.box(
		Color(NeonPalette.FOG.lerp(NeonPalette.NEON_VIOLET, 0.3), 0.85),
		Color(NeonPalette.NEON_CYAN, 0.8),
		4,
		0.0,
		0.0,
		0.0
	)
	close.add_theme_stylebox_override("normal", clear)
	close.add_theme_stylebox_override("hover", hover)
	close.add_theme_stylebox_override("pressed", NeonMenuStyle.entry_active())
	close.add_theme_stylebox_override("focus", hover)
	var x := NeonMenuIcon.new(&"close", NeonPalette.MOON, 11.0, 1.2)
	x.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	close.add_child(x)
	row.add_child(close)
	parent.add_child(NeonMenuStyle.divider())
	return close


## One pill per tab; [param pick] gets the tab index.
static func tab_row(parent: Control, names: PackedStringArray, pick: Callable) -> Array[Button]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var out: Array[Button] = []
	for i: int in names.size():
		var icon: StringName = TAB_ICONS[i] if i < TAB_ICONS.size() else &"gear"
		var b := NeonMenuStyle.icon_button(icon, names[i])
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(pick.bind(i))
		row.add_child(b)
		out.append(b)
	parent.add_child(NeonMenuStyle.divider())
	return out


## Lights up the pill of the current tab.
static func mark_tabs(pills: Array[Button], current: int) -> void:
	for i: int in pills.size():
		var b := pills[i]
		NeonMenuStyle.style_button(b, i == current)
		for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
			var sb := b.get_theme_stylebox(state) as StyleBoxFlat
			if sb != null:
				sb.content_margin_left = 20.0
				sb.content_margin_right = 8.0
		b.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ENTRY - 1)


## Left column: framed preview picture and the info box. Returns {title, text}.
static func side_column(parent: Control, preview: Texture2D) -> Dictionary:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 150.0
	col.add_theme_constant_override("separation", 6)
	parent.add_child(col)
	var frame := PanelContainer.new()
	var fb := NeonMenuStyle.box(
		Color(NeonPalette.NIGHT_SKY, 1.0),
		NeonPalette.NEON_CYAN.lerp(NeonMenuStyle.accent, 0.4),
		5,
		4.0,
		1.0,
		1.0
	)
	frame.add_theme_stylebox_override("panel", fb)
	col.add_child(frame)
	var pic := TextureRect.new()
	pic.texture = preview
	pic.custom_minimum_size = Vector2(148.0, 98.0)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.add_child(pic)
	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", NeonMenuStyle.card(6.0))
	info.custom_minimum_size.y = 44.0
	NeonMenuStyle.glass_panel(info, NeonMenuBg.Kind.CARD, 5.0)
	col.add_child(info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	info.add_child(row)
	var ic := NeonMenuIcon.new(&"info", NeonMenuStyle.heading_color, 9.0, 1.0)
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(ic)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 2)
	row.add_child(texts)
	var title := GlassLabel.make(texts, NeonPalette.MOON, NeonMenuStyle.SIZE_ENTRY, true)
	var text := GlassLabel.make(texts, NeonMenuStyle.heading_color, NeonMenuStyle.SIZE_SMALL, false)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return {"title": title, "text": text}


## Footer: reset on the left, cancel and apply on the right. Returns the buttons.
static func footer(parent: Control) -> Dictionary:
	parent.add_child(NeonMenuStyle.divider())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var reset := NeonMenuStyle.icon_button(&"reset", "Auf Standard zurücksetzen")
	row.add_child(reset)
	var hints := HintBar.new(6, 7)
	hints.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hints.set_hints(
		[["Q/E", "Tabs"], ["←/→", "Ändern"], ["Esc", "Schließen"]],
		[["LB/RB", "Tabs"], ["←/→", "Ändern"], ["B", "Schließen"]]
	)
	row.add_child(hints)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var cancel := NeonMenuStyle.icon_button(&"close", "Abbrechen")
	cancel.custom_minimum_size.x = 70.0
	row.add_child(cancel)
	var apply := NeonMenuStyle.icon_button(&"check", "Übernehmen", true)
	apply.custom_minimum_size.x = 80.0
	row.add_child(apply)
	return {"reset": reset, "cancel": cancel, "apply": apply}


## Small label helper for the info box.
class GlassLabel:
	static func make(parent: Control, col: Color, size: int, medium: bool) -> Label:
		var l := Label.new()
		l.add_theme_color_override("font_color", col)
		l.add_theme_font_size_override("font_size", size)
		var f := UiFonts.sans_medium() if medium else UiFonts.sans()
		if f != null:
			l.add_theme_font_override("font", f)
		parent.add_child(l)
		return l
