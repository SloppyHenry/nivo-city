class_name BuildDockFrame
extends RefCounted
## Builds the five areas of the map editor HUD ([BuildDockLayout] has the
## measures). Callbacks come in as a Dictionary; the nodes [BuildDock] fills
## later go back in a Dictionary.


## Top bar: logo, file and history buttons, FPS and mode on the right.
static func top_bar(root: Control, cb: Dictionary) -> Dictionary:
	var p := BuildDockLayout.panel(root, false)
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	p.offset_left = BuildDockLayout.MARGIN
	p.offset_right = -BuildDockLayout.MARGIN
	p.offset_top = 3.0
	p.offset_bottom = 3.0 + BuildDockLayout.TOP_H
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	p.add_child(row)
	BuildDockLayout.icon(row, &"skyline", 15.0, NeonPalette.NEON_PINK)
	var logo := VBoxContainer.new()
	logo.add_theme_constant_override("separation", -2)
	row.add_child(logo)
	BuildDockLayout.label(logo, "NIVO CITY", NeonMenuStyle.SIZE_ENTRY, NeonPalette.MOON, true)
	BuildDockLayout.label(logo, "MAP EDITOR", 5, NeonPalette.SCHEME_VIOLET_COOL)
	row.add_child(Control.new())
	row.add_child(BuildDockLayout.pill(&"new_game", "Neu", true, cb["map"] as Callable))
	row.add_child(BuildDockLayout.pill(&"folder", "Öffnen", false, cb["map"] as Callable))
	var save := BuildDockLayout.pill(&"save", "Speichern", false, cb["save"] as Callable)
	save.tooltip_text = "Karte speichern (Strg+S)"
	row.add_child(save)
	BuildDockLayout.vline(row)
	var undo := BuildDockLayout.pill(&"undo", "Rückgängig", false, cb["undo"] as Callable)
	undo.tooltip_text = "Rückgängig (Strg+Z)"
	row.add_child(undo)
	var redo := BuildDockLayout.pill(&"redo", "Wiederherstellen", false, cb["redo"] as Callable)
	redo.tooltip_text = "Wiederherstellen (Strg+Y)"
	row.add_child(redo)
	BuildDockLayout.spacer(row)
	var check := BuildDockLayout.square(&"gear", "Karte prüfen", false, cb["check"] as Callable)
	row.add_child(check)
	var fps := BuildDockLayout.badge(row, "60 FPS", NeonPalette.NEON_GREEN)
	BuildDockLayout.badge(row, "Bearbeitungsmodus", NeonPalette.UI_TEXT, true)
	return {"save": save, "undo": undo, "redo": redo, "fps": fps}


## Left: "Werkzeuge" with a two-column tile grid, the map card below.
static func tool_panel(root: Control) -> GridContainer:
	var p := BuildDockLayout.panel(root)
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	p.offset_left = BuildDockLayout.MARGIN
	p.offset_top = BuildDockLayout.SIDE_TOP
	p.offset_right = BuildDockLayout.MARGIN + BuildDockLayout.LEFT_W
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	p.add_child(col)
	BuildDockLayout.header(col, &"cube", "Werkzeuge", false)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	col.add_child(grid)
	var map := BuildDockLayout.panel(root)
	map.position = BuildDockLayout.MAP_RECT.position
	map.size = BuildDockLayout.MAP_RECT.size
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag := BuildDockLayout.label(
		map, "Karte", NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT, true
	)
	tag.size_flags_vertical = Control.SIZE_SHRINK_END
	tag.z_index = 1
	return grid


## Right: "Eigenschaften" with tool card and the tool's parameter bars.
static func properties(root: Control, close_cb: Callable) -> Dictionary:
	var p := BuildDockLayout.panel(root)
	p.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	p.offset_left = -BuildDockLayout.MARGIN - BuildDockLayout.RIGHT_W
	p.offset_right = -BuildDockLayout.MARGIN
	p.offset_top = BuildDockLayout.SIDE_TOP
	p.offset_bottom = -(
		BuildDockLayout.MARGIN + BuildDockLayout.STATUS_H + 4.0 + BuildDockLayout.CATALOG_H + 5.0
	)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	p.add_child(col)
	var x := BuildDockLayout.header(col, &"cube", "Eigenschaften", true)
	x.pressed.connect(close_cb)
	var card := HBoxContainer.new()
	card.add_theme_constant_override("separation", 5)
	col.add_child(card)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", NeonMenuStyle.entry_active())
	frame.custom_minimum_size = Vector2(24.0, 24.0)
	card.add_child(frame)
	var thumb := TextureRect.new()
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(thumb)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 0)
	card.add_child(texts)
	var title := BuildDockLayout.label(texts, "", NeonMenuStyle.SIZE_ROW, NeonPalette.MOON, true)
	var desc := BuildDockLayout.label(texts, "", 5, NeonPalette.SCHEME_VIOLET_COOL)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var params := VBoxContainer.new()
	params.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	params.theme = UiTheme.build(true)
	params.add_theme_constant_override("separation", 3)
	scroll.add_child(params)
	return {"panel": p, "title": title, "desc": desc, "thumb": thumb, "params": params}


## Catalog: category pills and search on top, card strip with arrows below.
static func catalog(root: Control, search_cb: Callable) -> Dictionary:
	var p := BuildDockLayout.panel(root)
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	p.offset_left = BuildDockLayout.MARGIN
	p.offset_right = -BuildDockLayout.MARGIN
	p.offset_bottom = -(BuildDockLayout.MARGIN + BuildDockLayout.STATUS_H + 4.0)
	p.offset_top = p.offset_bottom - BuildDockLayout.CATALOG_H
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	p.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	col.add_child(top)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tabs)
	var search := LineEdit.new()
	search.placeholder_text = "Suchen ..."
	search.custom_minimum_size = Vector2(100.0, 13.0)
	search.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	search.add_theme_stylebox_override("normal", NeonMenuStyle.stepper_box(false))
	search.add_theme_stylebox_override("focus", NeonMenuStyle.stepper_box(true))
	search.text_changed.connect(search_cb)
	top.add_child(search)
	col.add_child(NeonMenuStyle.divider())
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 3)
	col.add_child(strip)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 46.0
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	var left := BuildDockLayout.flat_icon(&"chevron_l", "Links", Vector2(10.0, 44.0))
	left.pressed.connect(func() -> void: scroll.scroll_horizontal -= 180)
	strip.add_child(left)
	strip.add_child(scroll)
	var right := BuildDockLayout.flat_icon(&"chevron_r", "Rechts", Vector2(10.0, 44.0))
	right.pressed.connect(func() -> void: scroll.scroll_horizontal += 180)
	strip.add_child(right)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 4)
	scroll.add_child(cards)
	return {"tabs": tabs, "cards": cards, "search": search}


## Status bar: map info on the left, view buttons and "Spiel starten" on the right.
static func status_bar(root: Control, play_cb: Callable, preview_cb: Callable) -> Dictionary:
	var p := BuildDockLayout.panel(root, false)
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	p.offset_left = BuildDockLayout.MARGIN
	p.offset_right = -BuildDockLayout.MARGIN
	p.offset_bottom = -BuildDockLayout.MARGIN + 2.0
	p.offset_top = p.offset_bottom - BuildDockLayout.STATUS_H
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	p.add_child(row)
	BuildDockLayout.icon(row, &"layers", 10.0, NeonPalette.MOON)
	var status := BuildDockLayout.label(row, "", NeonMenuStyle.SIZE_ROW, NeonPalette.UI_TEXT)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.clip_text = true
	var views := HBoxContainer.new()
	views.add_theme_constant_override("separation", 4)
	row.add_child(views)
	row.add_child(BuildDockLayout.pill(&"video", "Vorschau", false, preview_cb))
	var play := BuildDockLayout.pill(&"play", "Spiel starten", true, play_cb)
	play.tooltip_text = "Spielen (B)"
	play.custom_minimum_size.x = 70.0
	row.add_child(play)
	return {"status": status, "views": views}
