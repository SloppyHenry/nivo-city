class_name ShopUiView
extends RefCounted
## Builds and fills the playful diegetic Nivo-Glass hologram shop ([ShopUi]):
## 2-column illustrated shelf grid with stock/max/standing badges + instant 1× buy & "+ Korb",
## right column with product details and interactive multi-item shopping cart ("Warenkorb").


static func build(ui: ShopUi) -> Dictionary:
	var holo := HoloFrame.new("ShopHolo", 0.24)
	ui.add_child(holo)
	var v := {}
	_build_head(holo.body, ui, v)
	holo.body.add_child(NeonMenuStyle.divider())
	var mid := _box(holo.body, true, 6)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := _vscroll(mid)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)
	v["scroll"] = scroll
	v["grid"] = grid
	_build_cart_column(mid, ui, v)
	_build_footer(holo.body, v)
	return v


static func _box(parent: Control, horiz: bool, sep: int) -> BoxContainer:
	var b: BoxContainer = HBoxContainer.new() if horiz else VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	parent.add_child(b)
	return b


static func _vscroll(parent: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(s)
	return s


static func _build_head(parent: Control, ui: ShopUi, v: Dictionary) -> void:
	var head := _box(parent, true, 6)
	var left := _box(head, false, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v["titel"] = InventoryHoloView._lbl(left, "", 9, NeonPalette.MOON, true)
	v["zeiten"] = InventoryHoloView._lbl(left, "", 6, NeonPalette.UI_TEXT_DIM)
	v["tier"] = NeonMenuStyle.icon_button(&"heart", "Tier adoptieren", false)
	(v["tier"] as Button).pressed.connect(ui.adoption_requested.emit)
	head.add_child(v["tier"])
	v["geld"] = InventoryHoloView._lbl(head, "", 8, NeonPalette.NEON_YELLOW, true, true)
	var close := NeonMenuStyle.icon_button(&"close", "", false)
	close.custom_minimum_size = Vector2(16.0, 15.0)
	close.pressed.connect(ui.closed.emit)
	head.add_child(close)


static func _build_cart_column(parent: Control, ui: ShopUi, v: Dictionary) -> void:
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 148.0
	card.add_theme_stylebox_override("panel", NeonMenuStyle.card(5.0))
	parent.add_child(card)
	var col := _box(card, false, 4)
	var sel_row := _box(col, true, 5)
	v["sel_thumb"] = ItemThumb.new("", "", 22.0)
	sel_row.add_child(v["sel_thumb"])
	var sel_txt := _box(sel_row, false, 1)
	sel_txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v["sel_name"] = InventoryHoloView._lbl(sel_txt, "", 7, NeonPalette.MOON, true)
	(v["sel_name"] as Label).clip_text = true
	v["sel_meta"] = InventoryHoloView._lbl(sel_txt, "", 6, NeonPalette.UI_TEXT_DIM)
	col.add_child(NeonMenuStyle.divider())
	var cart_head := _box(col, true, 3)
	v["cart_title"] = InventoryHoloView._lbl(cart_head, "Warenkorb", 7, NeonPalette.NEON_CYAN, true)
	(v["cart_title"] as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v["cart_clear"] = _mini_btn("Leeren", false, ui.clear_cart)
	cart_head.add_child(v["cart_clear"])
	var items := _box(_vscroll(col), false, 3)
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v["cart_list"] = items
	col.add_child(NeonMenuStyle.divider())
	v["summe"] = InventoryHoloView._lbl(col, "", 7, NeonPalette.NEON_YELLOW, true, true)
	v["rest"] = InventoryHoloView._lbl(col, "", 6, NeonPalette.NEON_GREEN, false, true)
	v["pay"] = NeonMenuStyle.icon_button(&"check", "Bezahlen", true)
	(v["pay"] as Button).pressed.connect(ui.buy)
	col.add_child(v["pay"])


static func _build_footer(parent: Control, v: Dictionary) -> void:
	var row := _box(parent, true, 6)
	var note := InventoryHoloView._lbl(row, "", 6, NeonPalette.NEON_GREEN, true)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v["hinweis"] = note
	var hints := HintBar.new(6, 7)
	hints.set_hints(
		[["↑/↓", "Ware"], ["←/→", "Menge"], ["Enter", "Kaufen"], ["Esc", "Schließen"]],
		[["↑/↓", "Ware"], ["←/→", "Menge"], ["A", "Kaufen"], ["B", "Schließen"]]
	)
	row.add_child(hints)


static func show(ui: ShopUi, v: Dictionary) -> void:
	(v["titel"] as Label).text = str(ui.kind.get("name", ""))
	(v["zeiten"] as Label).text = hours_text(ui.kind)
	(v["geld"] as Label).text = UiFormat.money(ui.cash)
	(v["tier"] as Button).visible = ui.is_pet_shop()
	_fill_shelf(ui, v)
	_fill_cart(ui, v)


static func _fill_shelf(ui: ShopUi, v: Dictionary) -> void:
	var grid := v["grid"] as GridContainer
	for c: Node in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	var goods := ui.goods()
	for i: int in goods.size():
		var w := goods[i] as Dictionary
		grid.add_child(_shelf_card(ui, w, i, i == ui.chosen))


static func _shelf_card(ui: ShopUi, w: Dictionary, idx: int, selected: bool) -> PanelContainer:
	var id := str(w.get("id", ""))
	var art := str(w.get("art", ""))
	var accent := ItemThumb.category_color(ItemThumb.category_of(id, art))
	var is_locked := ui.locked(w)
	var owned := ui.owns(w)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", HoloFrame.tile_card(accent, selected, 4.0))
	if is_locked:
		card.modulate.a = 0.58
	card.gui_input.connect(
		func(e: InputEvent) -> void:
			if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
				ui.pick(idx)
	)
	var col := _box(card, false, 3)
	var top := _box(col, true, 4)
	top.add_child(ItemThumb.new(id, art, 22.0))
	var info := _box(top, false, 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	InventoryHoloView._lbl(info, str(w.get("name", id)), 6, NeonPalette.MOON, selected).clip_text = true
	var scol := (
		NeonPalette.SIGNAL_RED
		if is_locked
		else (NeonPalette.NEON_GREEN if owned else NeonPalette.UI_TEXT_DIM)
	)
	InventoryHoloView._lbl(info, _stock_text(ui, w, is_locked, owned), 5, scol, false, true)
	var bot := _box(col, true, 3)
	var price := ui.price_of(w, 1)
	var plbl := InventoryHoloView._lbl(
		bot,
		UiFormat.money(price) if price > 0 else UiFormat.free_label(),
		6,
		NeonPalette.NEON_GREEN if owned else NeonPalette.NEON_YELLOW,
		true,
		true
	)
	plbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not is_locked:
		_card_buttons(bot, ui, w, id, owned, int(ui.cart.get(id, 0)))
	return card


static func _card_buttons(
	row: HBoxContainer, ui: ShopUi, w: Dictionary, id: String, owned: bool, in_cart: int
) -> void:
	if owned:
		row.add_child(_mini_btn("Anziehen", false, ui.buy_single.bind(id)))
		return
	if in_cart > 0:
		row.add_child(_mini_btn("−", false, ui.add_to_cart.bind(id, -1)))
		InventoryHoloView._lbl(row, str(in_cart), 6, NeonPalette.MOON, true, true)
		var plus := _mini_btn("+", false, ui.add_to_cart.bind(id, 1))
		plus.disabled = in_cart >= maxi(1, int(w.get("max", 1)))
		row.add_child(plus)
		return
	row.add_child(_mini_btn("1×", false, ui.buy_single.bind(id)))
	row.add_child(_mini_btn("+ Korb", true, ui.add_to_cart.bind(id, 1)))


static func _fill_cart(ui: ShopUi, v: Dictionary) -> void:
	var w := ui.ware()
	(v["sel_thumb"] as ItemThumb).set_item(str(w.get("id", "")), str(w.get("art", "")))
	(v["sel_name"] as Label).text = str(w.get("name", ""))
	(v["sel_meta"] as Label).text = (
		"Max. %d · %s" % [maxi(1, int(w.get("max", 1))), UiFormat.money(ui.price_of(w, 1))]
		if not w.is_empty()
		else ""
	)
	var list := v["cart_list"] as VBoxContainer
	for c: Node in list.get_children():
		c.queue_free()
	var total_n := 0
	var cart_sum := 0
	for id: String in ui.cart:
		var qty := int(ui.cart[id])
		total_n += qty
		var cw := _find_ware(ui, id)
		if not cw.is_empty():
			cart_sum += ui.price_of(cw, qty)
			_cart_row(list, ui, cw, id, qty)
	(v["cart_title"] as Label).text = "Warenkorb (%d)" % total_n
	(v["cart_clear"] as Button).visible = total_n > 0
	if total_n == 0:
		var empty := InventoryHoloView._lbl(
			list, "Wähle + Korb für mehrere oder 1× Sofortkauf.", 5, NeonPalette.UI_TEXT_DIM
		)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var total := cart_sum if total_n > 0 else ui.price_of(w, ui.count)
	var ok := total <= ui.cash
	var sum_lbl := v["summe"] as Label
	sum_lbl.text = "Summe %s" % (UiFormat.money(total) if total > 0 else UiFormat.free_label())
	sum_lbl.add_theme_color_override(
		"font_color", NeonPalette.NEON_YELLOW if ok else NeonPalette.SIGNAL_RED
	)
	var rest_lbl := v["rest"] as Label
	rest_lbl.text = "Danach: %s" % UiFormat.money(ui.cash - total) if ok else "Nicht genug Gelt"
	rest_lbl.add_theme_color_override(
		"font_color", NeonPalette.NEON_GREEN if ok else NeonPalette.SIGNAL_RED
	)
	var pay := v["pay"] as Button
	pay.text = "Bezahlen (%d)" % total_n if total_n > 0 else "Kaufen (%d×)" % ui.count
	pay.disabled = not ok or (total_n == 0 and (w.is_empty() or ui.locked(w)))


static func _cart_row(list: VBoxContainer, ui: ShopUi, w: Dictionary, id: String, qty: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	list.add_child(row)
	var nm := InventoryHoloView._lbl(row, str(w.get("name", id)), 5, NeonPalette.UI_TEXT)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	row.add_child(_mini_btn("−", false, ui.add_to_cart.bind(id, -1)))
	InventoryHoloView._lbl(row, str(qty), 5, NeonPalette.MOON, true, true)
	var plus := _mini_btn("+", false, ui.add_to_cart.bind(id, 1))
	plus.disabled = qty >= maxi(1, int(w.get("max", 1)))
	row.add_child(plus)


static func _mini_btn(text: String, primary: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 13.0
	NeonMenuStyle.style_button(b, primary)
	b.add_theme_font_size_override("font_size", 5)
	b.pressed.connect(cb)
	return b


static func _find_ware(ui: ShopUi, id: String) -> Dictionary:
	for w: Variant in ui.goods():
		if w is Dictionary and str((w as Dictionary).get("id", "")) == id:
			return w as Dictionary
	return {}


static func _stock_text(ui: ShopUi, w: Dictionary, is_locked: bool, owned: bool) -> String:
	if is_locked:
		return "Ab Ansehen %d" % int(w.get("ansehen", 0))
	if owned:
		return "Im Besitz"
	var m := maxi(1, int(w.get("max", 1)))
	var id := str(w.get("id", ""))
	var bag := 0
	for entry: Variant in ui.life.get("inventar", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == id:
			bag = int((entry as Dictionary).get("anzahl", 0))
	var base := "Einzelstück" if m == 1 else "Max. %d" % m
	return "%s · Rucksack ×%d" % [base, bag] if bag > 0 else base


static func hint(v: Dictionary, text: String, col: Color) -> void:
	var label := v.get("hinweis") as Label
	if label != null:
		label.text = text
		label.add_theme_color_override(
			"font_color", NeonPalette.UI_TEXT_DIM if col == Color() else col
		)


static func hours_text(kind: Dictionary) -> String:
	var a := int(kind.get("oeffnet", 0))
	var b := int(kind.get("schliesst", 0))
	return (
		"Rund um die Uhr geöffnet"
		if a == b or (a == 0 and b == 24)
		else "Geöffnet %d–%d Uhr" % [a, b]
	)
