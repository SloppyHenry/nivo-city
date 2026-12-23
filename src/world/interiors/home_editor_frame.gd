class_name HomeEditorFrame
extends RefCounted
## Areas of the apartment editor HUD that differ from the map editor ([BuildDockFrame]
## places rail, context bar and properties for both): the slim top bar, the catalog card
## with price, the camera group and the cost labels of the status line, the toast.

## Camera group in the status line: action, icon, tooltip.
const CAMERA: Array = [
	[&"turn_left", &"chevron_l", "Kamera links drehen (Q)"],
	[&"turn_right", &"chevron_r", "Kamera rechts drehen (E)"],
	[&"top", &"top_view", "Draufsicht an/aus (T)"],
	[&"walls", &"cube", "Wände: Automatisch / 100 / 50 / 10 % (V)"],
	[&"focus", &"move", "Auf Auswahl zentrieren (F)"],
	[&"zoom_in", &"zoom_in", "Näher (+ / Mausrad)"],
	[&"zoom_out", &"zoom_out", "Weiter weg (- / Mausrad)"],
]
const CARD := Vector2(44.0, 44.0)


## Top bar: title "Einrichten", apartment name, undo/redo; cash and "Fertig" right.
static func top_bar(root: Control, cb: Dictionary) -> Dictionary:
	var p := BuildDockLayout.panel(root, false)
	p.name = "LeisteOben"
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	p.offset_left = BuildDockLayout.MARGIN
	p.offset_right = -BuildDockLayout.MARGIN
	p.offset_top = BuildDockLayout.MARGIN
	p.offset_bottom = BuildDockLayout.MARGIN + BuildDockLayout.TOP_H
	BuildDockLayout.slim(p, 2.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	p.add_child(row)
	BuildDockLayout.icon(row, &"home", 11.0, NeonMenuStyle.heading_color)
	BuildDockLayout.label(row, "EINRICHTEN", NeonMenuStyle.SIZE_ROW, NeonPalette.MOON, true)
	var title := BuildDockLayout.label(row, "", NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT_DIM)
	title.name = "Wohnung"
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	BuildDockLayout.vline(row)
	var undo := BuildDockLayout.square(
		&"undo", "Rückgängig (Strg+Z)", false, cb["undo"] as Callable
	)
	row.add_child(undo)
	var redo := BuildDockLayout.square(
		&"redo", "Wiederherstellen (Strg+Y)", false, cb["redo"] as Callable
	)
	row.add_child(redo)
	BuildDockLayout.spacer(row)
	BuildDockLayout.icon(row, &"coins", 9.0, NeonPalette.NEON_YELLOW)
	var cash := BuildDockLayout.label(row, "", NeonMenuStyle.SIZE_ROW, NeonPalette.MOON, true)
	cash.name = "Guthaben"
	cash.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cash.tooltip_text = "Dein Bargeld"
	BuildDockLayout.vline(row)
	var done := BuildDockLayout.pill(&"check", "Fertig", true, cb["done"] as Callable)
	done.name = "Fertig"
	done.tooltip_text = "Einrichten beenden (Esc)"
	row.add_child(done)
	return {"title": title, "undo": undo, "redo": redo, "cash": cash, "done": done}


## Right part of the status line: camera group, running cost, rest of the cash, area.
static func status_right(row: HBoxContainer, cam_cb: Callable) -> Dictionary:
	var cost := BuildDockLayout.label(row, "", 5, NeonPalette.MOON)
	cost.name = "Kosten"
	var rest := BuildDockLayout.label(row, "", 5, NeonPalette.UI_TEXT_DIM)
	rest.name = "Rest"
	var area := BuildDockLayout.label(row, "", 5, NeonPalette.UI_TEXT_DIM)
	area.name = "Flaeche"
	BuildDockLayout.vline(row)
	var group := HBoxContainer.new()
	group.name = "Kamera"
	group.add_theme_constant_override("separation", 1)
	row.add_child(group)
	for c: Array in CAMERA:
		var act: StringName = c[0]
		var b := BuildDockLayout.square(
			c[1] as StringName, str(c[2]), false, cam_cb.bind(act), 11.0
		)
		b.name = str(act)
		group.add_child(b)
	return {"cost": cost, "rest": rest, "area": area, "camera": group}


## Toast under the top bar for results and errors (hidden until [method HomeEditorDock.toast]).
static func toast(root: Control) -> Label:
	var p := BuildDockLayout.panel(root, false)
	p.name = "Meldung"
	p.visible = false
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.offset_top = BuildDockLayout.SIDE_TOP
	BuildDockLayout.slim(p, 2.0)
	var l := BuildDockLayout.label(p, "", NeonMenuStyle.SIZE_SMALL, NeonPalette.NEON_GREEN, true)
	return l


## Catalog card: picture (or color swatch), name, price; a small heart for favorites.
static func card(it: Dictionary, active: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	var price := HomeEditorItems.card_text(it)
	var stored := int(it.get("stock", 0)) > 0
	b.tooltip_text = "%s · %s\nRechtsklick: Favorit" % [it["name"], price]
	b.custom_minimum_size = CARD
	NeonMenuStyle.style_button(b, active)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	col.add_child(_picture(it))
	var name_l := BuildDockLayout.label(col, str(it["name"]), 5, NeonPalette.UI_TEXT, active)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var price_col := NeonMenuStyle.heading_color if stored else NeonPalette.NEON_YELLOW
	var price_l := BuildDockLayout.label(col, price, 5, price_col)
	price_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if bool(it.get("fav", false)):
		var heart := NeonVectorIcon.new(&"heart_fill", NeonPalette.NEON_PINK, 6.0, 1.0)
		heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heart.position = Vector2(2.0, 2.0)
		heart.size = Vector2(7.0, 7.0)
		b.add_child(heart)
	b.pressed.connect(cb)
	return b


static func _picture(it: Dictionary) -> Control:
	if HomeSurfaceLook.has(str(it.get("key", ""))):
		return _surface_picture(str(it["key"]))
	if it.has("swatch"):
		var sw := ColorRect.new()
		sw.color = it["swatch"] as Color
		sw.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return sw
	var pic := TextureRect.new()
	pic.texture = BuildDockItems.tex(it)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic


## A piece of the wallpaper or floor as it looks in the room.
static func _surface_picture(key: String) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = HomeSurfaceLook.texture(key)
	pic.self_modulate = HomeSurfaceLook.tint(key)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic


## Makes the key digits of the rail readable without covering the icon: small, bright,
## with a thin dark outline, tucked into the button's lower right corner.
static func key_badges(list: BuildToolList) -> void:
	for b: Button in list.buttons.values():
		for c: Node in b.get_children():
			var l := c as Label
			if l == null:
				continue
			l.add_theme_font_size_override("font_size", 6)
			l.add_theme_color_override("font_color", NeonPalette.MOON)
			l.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
			l.add_theme_constant_override("outline_size", 2)
			var f := UiFonts.sans_medium()
			if f != null:
				l.add_theme_font_override("font", f)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			l.grow_vertical = Control.GROW_DIRECTION_BEGIN
			l.offset_left = -6.0
			l.offset_top = -8.0
			l.offset_right = -0.5
			l.offset_bottom = 0.5
