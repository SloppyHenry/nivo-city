class_name InventoryHoloView
extends RefCounted
## Builds and fills the 3-column diegetic Nivo-Glass hologram UI for [InventoryPanel]:
## floating top tabs, left character stats spine with dual reputation ring, centre 2-column
## thumbnail tile grid, right detail inspector with direct actions, and bottom amber [HintBar].


static func build(owner: Control, on_tab: Callable, on_close: Callable) -> Dictionary:
	var holo := HoloFrame.new("InventoryHolo")
	owner.add_child(holo)
	var top := _build_top(holo.body, on_tab, on_close)
	holo.body.add_child(NeonMenuStyle.divider())
	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 6)
	holo.body.add_child(mid)
	var spine := _build_spine(mid)
	var grid_scroll := ScrollContainer.new()
	grid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(grid_scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid_scroll.add_child(grid)
	var inspector := _build_inspector(mid)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	holo.body.add_child(foot)
	var note := _lbl(foot, "", 6, NeonPalette.NEON_ORANGE)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hints := HintBar.new(6, 7)
	hints.set_hints(
		[
			["Tab", "Tab"],
			["↑/↓", "Wählen"],
			["Enter", "Benutzen"],
			["G", "Schenken"],
			["V", "Verkaufen"],
			["Entf", "Weg"],
			["Esc", "Zu"]
		],
		[
			["LB/RB", "Tab"],
			["↑/↓", "Wählen"],
			["A", "Benutzen"],
			["←", "Schenken"],
			["Y", "Verkaufen"],
			["X", "Weg"],
			["B", "Zu"]
		]
	)
	foot.add_child(hints)
	return {
		"holo": holo,
		"tabs": top["tabs"],
		"spine": spine,
		"grid": grid,
		"inspector": inspector,
		"note": note,
	}


static func _build_top(parent: Control, on_tab: Callable, on_close: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	row.add_child(HudParts.icon(&"bag", NeonMenuStyle.heading_color, 11.0))
	_lbl(row, "Inventar", 9, NeonPalette.MOON, true)
	row.add_child(KeyCap.cap("Tab", 6))
	var tabs: Array[Button] = []
	for i: int in InventoryPanel.TABS.size():
		var b := Button.new()
		b.text = InventoryPanel.TABS[i]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		NeonMenuStyle.style_button(b, i == 0)
		b.add_theme_font_size_override("font_size", 6)
		b.pressed.connect(on_tab.bind(i))
		row.add_child(b)
		tabs.append(b)
	var close := NeonMenuStyle.icon_button(&"close", "", false)
	close.custom_minimum_size = Vector2(16.0, 15.0)
	close.tooltip_text = "Schließen (Esc)"
	close.pressed.connect(on_close)
	row.add_child(close)
	return {"tabs": tabs}


static func _build_spine(parent: Control) -> Dictionary:
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 86.0
	card.add_theme_stylebox_override("panel", NeonMenuStyle.card(5.0))
	parent.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	card.add_child(col)
	var name_lbl := _lbl(col, "Spieler", 7, NeonPalette.MOON, true)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ring := RepRing.new()
	col.add_child(ring)
	col.add_child(NeonMenuStyle.divider())
	var rep := _lbl(col, "", 6, NeonPalette.NEON_GREEN)
	var street := _lbl(col, "", 6, NeonPalette.NEON_PINK)
	var slots := _lbl(col, "", 6, NeonMenuStyle.heading_color)
	col.add_child(NeonMenuStyle.divider())
	var cash := _lbl(col, "", 7, NeonPalette.NEON_YELLOW, true)
	var bank := _lbl(col, "", 6, NeonMenuStyle.heading_color)
	return {
		"name": name_lbl,
		"ring": ring,
		"rep": rep,
		"street": street,
		"slots": slots,
		"cash": cash,
		"bank": bank,
	}


static func _build_inspector(parent: Control) -> Dictionary:
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 132.0
	card.add_theme_stylebox_override("panel", NeonMenuStyle.card(6.0))
	parent.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)
	var cat := _lbl(col, "", 6, NeonMenuStyle.heading_color, true)
	var title := _lbl(col, "", 8, NeonPalette.MOON, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var thumb_box := CenterContainer.new()
	thumb_box.custom_minimum_size.y = 44.0
	col.add_child(thumb_box)
	var thumb := ItemThumb.new("", "", 36.0)
	thumb_box.add_child(thumb)
	var details := _lbl(col, "", 6, NeonPalette.UI_TEXT_DIM)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 3)
	col.add_child(actions)
	return {"cat": cat, "title": title, "thumb": thumb, "details": details, "actions": actions}


static func item_tile(entry: Dictionary, selected: bool, on_pick: Callable) -> Button:
	var id := str(entry.get("id", ""))
	var cat := ItemThumb.category_of(id)
	var accent := ItemThumb.category_color(cat)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0.0, 34.0)
	var sb := HoloFrame.tile_card(accent, selected, 4.0)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", HoloFrame.tile_card(NeonMenuStyle.rim, true, 4.0))
	b.add_theme_stylebox_override("pressed", HoloFrame.tile_card(accent, true, 4.0))
	b.pressed.connect(on_pick)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	row.add_theme_constant_override("separation", 5)
	b.add_child(row)
	var thumb := ItemThumb.new(id, "", 22.0)
	thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(thumb)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)
	var title := _lbl(col, str(entry.get("name", id)), 6, NeonPalette.MOON, selected)
	title.clip_text = true
	var sub := HBoxContainer.new()
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sub)
	var qty := _lbl(sub, "×%d" % int(entry.get("anzahl", 1)), 6, NeonPalette.UI_TEXT, true)
	qty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var price := int(entry.get("preis", 0))
	var ptxt := UiFormat.money(price) if price > 0 else "Auftrag"
	_lbl(sub, ptxt, 6, NeonPalette.NEON_YELLOW if price > 0 else NeonPalette.UI_TEXT_DIM, true)
	return b


## A text tile; with the picture of [param image_id] ([ItemThumb]) beside it if there is one.
static func info_tile(
	title_text: String, sub_text: String, accent: Color, image_id := ""
) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", HoloFrame.tile_card(accent, false, 5.0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	if ItemThumb.image_of(image_id) == null:
		card.add_child(col)
	else:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		card.add_child(row)
		row.add_child(ItemThumb.new(image_id, "", 30.0))
		col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(col)
	_lbl(col, title_text, 7, NeonPalette.MOON, true)
	_lbl(col, sub_text, 6, NeonPalette.UI_TEXT_DIM)
	return card


static func fill_spine(sp: Dictionary, state: ClientState) -> void:
	var ruf: Dictionary = state.life.get("ruf", {})
	var st := int(ruf.get("ansehen", 0))
	var sr := int(ruf.get("strassenruf", 0))
	(sp["name"] as Label).text = state.name if not state.name.is_empty() else "Spieler"
	var ring := sp["ring"] as RepRing
	ring.standing = st
	ring.street = sr
	ring.queue_redraw()
	(sp["rep"] as Label).text = "Ansehen %d" % st
	(sp["street"] as Label).text = "Straßenruf %d" % sr
	(sp["slots"] as Label).text = "Stapel %d" % (state.life.get("inventar", []) as Array).size()
	(sp["cash"] as Label).text = UiFormat.money(state.cash)
	(sp["bank"] as Label).text = "Konto %s" % UiFormat.money(state.bank) if state.bank != 0 else ""


static func _lbl(parent: Node, text: String, sz: int, col: Color, med: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := UiFonts.sans_medium() if med else UiFonts.sans()
	if f != null:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


## Dual-arc reputation ring for the character stats spine (Ansehen green + Straßenruf pink).
class RepRing:
	extends Control
	var standing := 0
	var street := 0

	func _init() -> void:
		custom_minimum_size = Vector2(44.0, 44.0)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r1 := minf(c.x, c.y) - 3.0
		var r2 := r1 - 5.0
		draw_arc(c, r1, 0.0, TAU, 24, Color(NeonPalette.NEON_VIOLET, 0.22), 2.5, true)
		draw_arc(
			c,
			r1,
			-PI * 0.5,
			-PI * 0.5 + TAU * clampf(standing / 100.0, 0.0, 1.0),
			24,
			NeonPalette.NEON_GREEN,
			2.5,
			true
		)
		draw_arc(c, r2, 0.0, TAU, 24, Color(NeonPalette.NEON_PINK, 0.18), 2.0, true)
		draw_arc(
			c,
			r2,
			-PI * 0.5,
			-PI * 0.5 + TAU * clampf(street / 100.0, 0.0, 1.0),
			24,
			NeonPalette.NEON_PINK,
			2.0,
			true
		)
		var f := UiFonts.sans_medium()
		if f != null:
			draw_string(
				f,
				Vector2(0.0, c.y + 3.0),
				str(standing + street),
				HORIZONTAL_ALIGNMENT_CENTER,
				size.x,
				8,
				NeonPalette.MOON
			)
