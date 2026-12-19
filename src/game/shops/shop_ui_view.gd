class_name ShopUiView
extends RefCounted
## Builds and fills the buying menu ([ShopUi]) in the workshop's glass look
## ([WorkshopWidgets]), on the 640 × 360 UI grid.

const PANEL := Rect2(160, 46, 320, 262)
const LIST_HEIGHT := 150
const HELP := "↑↓ Ware · ←→ Menge · Enter/A kaufen · Esc/B zurück"
const HELP_PET := "↑↓ Ware · ←→ Menge · Enter/A kaufen · T/Y Tier · Esc/B zurück"


## The widgets of [param ui]: {titel, zeiten, geld, liste, menge, summe, hinweis, tier}.
static func build(ui: ShopUi) -> Dictionary:
	var dim := ColorRect.new()
	dim.color = Color(NeonPalette.NIGHT_SKY, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(dim)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	WorkshopWidgets.panel(ui, PANEL).add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var v := {}
	v["titel"] = WorkshopWidgets.label(head, "", 10, WorkshopWidgets.ACCENT, true)
	(v["titel"] as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v["geld"] = WorkshopWidgets.label(head, "", 8, WorkshopWidgets.MONEY, true)
	v["zeiten"] = WorkshopWidgets.label(box, "", 6, WorkshopWidgets.DIM)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, LIST_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	v["scroll"] = scroll
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)
	v["liste"] = list
	var amount := HBoxContainer.new()
	amount.add_theme_constant_override("separation", 6)
	box.add_child(amount)
	WorkshopWidgets.label(amount, "Menge", 7, WorkshopWidgets.DIM)
	WorkshopWidgets.button(amount, "−", false, func() -> void: ui.step_count(-1))
	v["menge"] = WorkshopWidgets.label(amount, "1", 8, WorkshopWidgets.TEXT, true)
	WorkshopWidgets.button(amount, "+", false, func() -> void: ui.step_count(1))
	v["summe"] = WorkshopWidgets.label(amount, "", 8, WorkshopWidgets.MONEY, true)
	(v["summe"] as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(v["summe"] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	box.add_child(buttons)
	WorkshopWidgets.button(buttons, "Kaufen", true, ui.buy)
	v["tier"] = WorkshopWidgets.button(
		buttons, "Tier adoptieren", false, ui.adoption_requested.emit
	)
	WorkshopWidgets.button(buttons, "Schließen", false, ui.closed.emit)
	v["hinweis"] = WorkshopWidgets.label(box, "", 6, WorkshopWidgets.DIM)
	return v


## Fills [param v] from the state of [param ui].
static func show(ui: ShopUi, v: Dictionary) -> void:
	(v["titel"] as Label).text = str(ui.kind.get("name", "")).to_upper()
	(v["geld"] as Label).text = "◎ " + WorkshopWidgets.money(ui.cash)
	(v["zeiten"] as Label).text = hours_text(ui.kind)
	(v["tier"] as Button).visible = ui.is_pet_shop()
	var list := v["liste"] as VBoxContainer
	for c: Node in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var goods := ui.goods()
	for i: int in goods.size():
		var row := _row(ui, goods[i], i == ui.chosen)
		row.gui_input.connect(
			func(e: InputEvent) -> void:
				var mb := e as InputEventMouseButton
				if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					ui.pick(i)
		)
		list.add_child(row)
		if i == ui.chosen:
			(v["scroll"] as ScrollContainer).ensure_control_visible.call_deferred(row)
	(v["menge"] as Label).text = str(ui.count)
	var total := ui.price_of(ui.ware(), ui.count)
	(v["summe"] as Label).text = (
		("Summe ◎ " + WorkshopWidgets.money(total)) if total > 0 else "kostenlos"
	)
	(v["summe"] as Label).add_theme_color_override(
		"font_color", WorkshopWidgets.MONEY if total <= ui.cash else WorkshopWidgets.BAD
	)


static func hint(v: Dictionary, text: String, col: Color) -> void:
	var label := v.get("hinweis") as Label
	if label == null:
		return
	label.text = text
	label.add_theme_color_override("font_color", WorkshopWidgets.DIM if col == Color() else col)


## "Rund um die Uhr" or "Geöffnet 17–6 Uhr".
static func hours_text(kind: Dictionary) -> String:
	var a := int(kind.get("oeffnet", 0))
	var b := int(kind.get("schliesst", 0))
	if a == b or (a == 0 and b == 24):
		return "Rund um die Uhr geöffnet"
	return "Geöffnet %d–%d Uhr" % [a, b]


static func _row(ui: ShopUi, w: Dictionary, selected: bool) -> Control:
	var choice := {"name": str(w.get("name", w.get("id", "")))}
	var owned := ui.owns(w)
	var row := WorkshopWidgets.row(choice, int(w.get("preis", 0)), owned, selected)
	var tag := row.get_child(0).get_child(row.get_child(0).get_child_count() - 1) as Label
	if owned:
		tag.text = "anziehen" if str(w.get("art", "")) == "kleidung" else "im Regal"
	var need := int(w.get("ansehen", 0))
	if need > int((ui.life.get("ruf", {}) as Dictionary).get("ansehen", 0)):
		tag.text = "ab Ansehen %d" % need
		tag.add_theme_color_override("font_color", WorkshopWidgets.BAD)
	return row
